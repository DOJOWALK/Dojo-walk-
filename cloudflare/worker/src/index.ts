interface Env {
  DB: D1Database;
  API_TOKEN: string;
}

type JsonRecord = Record<string, unknown>;

const json = (value: unknown, status = 200): Response =>
  new Response(JSON.stringify(value), {
    status,
    headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" },
  });

function safeEqual(a: string, b: string): boolean {
  const encoder = new TextEncoder();
  const left = encoder.encode(a);
  const right = encoder.encode(b);
  let diff = left.length ^ right.length;
  const length = Math.max(left.length, right.length);
  for (let i = 0; i < length; i++) diff |= (left[i] ?? 0) ^ (right[i] ?? 0);
  return diff === 0;
}

function isRecord(value: unknown): value is JsonRecord {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function requiredString(value: unknown, field: string): string {
  if (typeof value !== "string" || value.trim().length === 0 || value.length > 200) {
    throw new Error(`Invalid ${field}`);
  }
  return value;
}

function isoOrNow(value: unknown): string {
  if (typeof value === "string" && !Number.isNaN(Date.parse(value))) {
    return new Date(value).toISOString();
  }
  return new Date().toISOString();
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);

    if (request.method === "GET" && url.pathname === "/health") {
      return json({ app: "DOJO WALK", status: "ok" });
    }

    if (url.pathname !== "/v1/sync" || request.method !== "POST") {
      return json({ error: "Not found" }, 404);
    }

    if (!env.API_TOKEN) return json({ error: "API is not configured" }, 503);
    const auth = request.headers.get("authorization") ?? "";
    const supplied = auth.startsWith("Bearer ") ? auth.slice(7) : "";
    if (!safeEqual(supplied, env.API_TOKEN)) return json({ error: "Unauthorized" }, 401);

    const contentLength = Number(request.headers.get("content-length") ?? "0");
    if (contentLength > 256 * 1024) return json({ error: "Payload too large" }, 413);

    try {
      const raw = await request.text();
      if (new TextEncoder().encode(raw).byteLength > 256 * 1024) {
        return json({ error: "Payload too large" }, 413);
      }
      const body: unknown = JSON.parse(raw);
      if (!isRecord(body)) return json({ error: "Invalid payload" }, 400);

      const customers = Array.isArray(body.customers) ? body.customers : [];
      const walks = Array.isArray(body.walks) ? body.walks : [];
      const payments = Array.isArray(body.payments) ? body.payments : [];
      const expenses = Array.isArray(body.expenses) ? body.expenses : [];
      if (customers.length > 200 || walks.length > 200 || payments.length > 500 || expenses.length > 500) {
        return json({ error: "Too many records in one sync batch" }, 413);
      }

      const now = new Date().toISOString();
      const statements: D1PreparedStatement[] = [];

      for (const value of customers) {
        if (!isRecord(value)) throw new Error("Invalid customer record");
        const id = requiredString(value.id, "customer id");
        statements.push(env.DB.prepare(
          "INSERT INTO customers (id, payload, updated_at) VALUES (?, ?, ?) " +
          "ON CONFLICT(id) DO UPDATE SET payload=excluded.payload, updated_at=excluded.updated_at"
        ).bind(id, JSON.stringify(value), now));
      }

      for (const value of walks) {
        if (!isRecord(value)) throw new Error("Invalid walk record");
        const id = requiredString(value.id, "walk id");
        const customerId = requiredString(value.customerId, "walk customer id");
        const startedAt = isoOrNow(value.startedAt);
        const finishedAt = typeof value.finishedAt === "string" ? isoOrNow(value.finishedAt) : null;
        // Keep the full route only in route_points; duplicating it inside the JSON
        // payload would waste D1 storage as GPS histories grow.
        const walkPayload = { ...value };
        delete walkPayload.route;
        statements.push(env.DB.prepare(
          "INSERT INTO walks (id, customer_id, started_at, finished_at, payload, updated_at) VALUES (?, ?, ?, ?, ?, ?) " +
          "ON CONFLICT(id) DO UPDATE SET customer_id=excluded.customer_id, started_at=excluded.started_at, " +
          "finished_at=excluded.finished_at, payload=excluded.payload, updated_at=excluded.updated_at"
        ).bind(id, customerId, startedAt, finishedAt, JSON.stringify(walkPayload), now));

        if (Array.isArray(value.route)) {
          if (value.route.length > 1000) throw new Error("A walk route exceeds the 1000 point batch limit");
          for (let i = 0; i < value.route.length; i++) {
            const point = value.route[i];
            if (!isRecord(point) || typeof point.lat !== "number" || typeof point.lon !== "number" ||
                !Number.isFinite(point.lat) || !Number.isFinite(point.lon) ||
                Math.abs(point.lat) > 90 || Math.abs(point.lon) > 180) {
              throw new Error("Invalid GPS route point");
            }
            statements.push(env.DB.prepare(
              "INSERT INTO route_points (walk_id, point_index, latitude, longitude, accuracy, recorded_at) " +
              "VALUES (?, ?, ?, ?, ?, NULL) ON CONFLICT(walk_id, point_index) DO UPDATE SET " +
              "latitude=excluded.latitude, longitude=excluded.longitude, accuracy=excluded.accuracy"
            ).bind(id, i, point.lat, point.lon,
              typeof point.accuracy === "number" ? point.accuracy : null));
          }
        }
      }

      const addFinance = (items: unknown[], kind: "payment" | "expense") => {
        for (const value of items) {
          if (!isRecord(value)) throw new Error(`Invalid ${kind} record`);
          const id = requiredString(value.id, `${kind} id`);
          statements.push(env.DB.prepare(
            "INSERT INTO finance_records (id, record_type, occurred_at, payload, updated_at) VALUES (?, ?, ?, ?, ?) " +
            "ON CONFLICT(id) DO UPDATE SET record_type=excluded.record_type, occurred_at=excluded.occurred_at, " +
            "payload=excluded.payload, updated_at=excluded.updated_at"
          ).bind(id, kind, isoOrNow(value.date), JSON.stringify(value), now));
        }
      };
      addFinance(payments, "payment");
      addFinance(expenses, "expense");

      // Keep each D1 batch comfortably small. Upserts make retries safe if a later chunk fails.
      for (let offset = 0; offset < statements.length; offset += 100) {
        await env.DB.batch(statements.slice(offset, offset + 100));
      }
      await env.DB.prepare(
        "INSERT INTO sync_metadata (key, value, updated_at) VALUES ('last_successful_sync', ?, ?) " +
        "ON CONFLICT(key) DO UPDATE SET value=excluded.value, updated_at=excluded.updated_at"
      ).bind(now, now).run();

      return json({
        ok: true,
        accepted: {
          customers: customers.length,
          walks: walks.length,
          payments: payments.length,
          expenses: expenses.length,
        },
        syncedAt: now,
      });
    } catch (error) {
      return json({ error: error instanceof Error ? error.message : "Invalid sync request" }, 400);
    }
  },
};
