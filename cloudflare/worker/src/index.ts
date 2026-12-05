import { validateFinanceRecord } from "./finance-validation.mjs";
import { readSyncCollections } from "./sync-validation.mjs";
import { validateRoutePoint } from "./route-validation.mjs";
import { handleBillingRequest } from "./billing-api.mjs";
const json = (value, status = 200) =>
  new Response(JSON.stringify(value), { status, headers: {
    "content-type": "application/json; charset=utf-8", "cache-control": "no-store",
    "pragma": "no-cache",
  }});
function isRecord(value) {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}
function requiredString(value, field, max = 200) {
  if (typeof value !== "string" || value.trim().length === 0 || value.length > max) throw new Error(`Invalid ${field}`);
  return value.trim();
}
function isoOrNow(value) {
  return typeof value === "string" && !Number.isNaN(Date.parse(value)) ? new Date(value).toISOString() : new Date().toISOString();
}
function toHex(bytes) { return Array.from(bytes, b => b.toString(16).padStart(2, "0")).join(""); }
function fromHex(value) {
  const out = new Uint8Array(value.length / 2);
  for (let i = 0; i < out.length; i++) out[i] = parseInt(value.slice(i * 2, i * 2 + 2), 16);
  return out;
}
async function sha256(value) {
  return toHex(new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value))));
}
async function passwordHash(password, salt) {
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(password), "PBKDF2", false, ["deriveBits"]);
  const bits = await crypto.subtle.deriveBits({ name: "PBKDF2", hash: "SHA-256", salt, iterations: 100000 }, key, 256);
  return toHex(new Uint8Array(bits));
}
function randomToken() {
  const bytes = crypto.getRandomValues(new Uint8Array(32));
  return btoa(String.fromCharCode(...bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}
function stableNumericWalkId(source) {
  let hash = 2166136261;
  for (let i = 0; i < source.length; i++) {
    hash ^= source.charCodeAt(i);
    hash = Math.imul(hash, 16777619) >>> 0;
  }
  const suffix = (hash % 999999999) || 1;
  return "4" + String(suffix).padStart(9, "0");
}
function validEmail(value) { return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value) && value.length <= 254; }
async function authenticated(request, env) {
  const header = request.headers.get("authorization") ?? "";
  const token = header.startsWith("Bearer ") ? header.slice(7) : "";
  if (token.length < 30 || token.length > 200) return null;
  const hash = await sha256(token);
  const row = await env.DB.prepare(
    "SELECT s.id AS session_id, s.user_id, s.device_id, u.email FROM auth_sessions s " +
    "JOIN auth_users u ON u.id=s.user_id JOIN auth_devices d ON d.user_id=s.user_id AND d.device_id=s.device_id " +
    "WHERE s.token_hash=? AND s.revoked_at IS NULL AND s.expires_at>? AND s.created_at>? AND d.revoked_at IS NULL"
  ).bind(hash, new Date().toISOString(), new Date(Date.now() - 30 * 24 * 60 * 60 * 1000).toISOString()).first();
  return row ?? null;
}
async function syncData(request, env, userId) {
  const contentLength = Number(request.headers.get("content-length") ?? "0");
  if (contentLength > 256 * 1024) return json({ error: "Payload too large" }, 413);
  try {
    const raw = await request.text();
    if (new TextEncoder().encode(raw).byteLength > 256 * 1024) return json({ error: "Payload too large" }, 413);
    const body = JSON.parse(raw);
    if (!isRecord(body)) return json({ error: "Invalid payload" }, 400);
    const { customers, bookings, walks, payments, expenses, deletions } = readSyncCollections(body);
    if (customers.length > 200 || bookings.length > 200 || walks.length > 200 || payments.length > 500 || expenses.length > 500 || deletions.length > 500) return json({ error: "Too many records in one sync batch" }, 413);
    const now = new Date().toISOString();
    const statements = [];
    for (const value of customers) {
      if (!isRecord(value)) throw new Error("Invalid customer record");
      const id = requiredString(value.id, "customer id");
      statements.push(env.DB.prepare("INSERT INTO cloud_customers (user_id,id,payload,updated_at) VALUES (?,?,?,?) ON CONFLICT(user_id,id) DO UPDATE SET payload=excluded.payload,updated_at=excluded.updated_at").bind(userId, id, JSON.stringify(value), now));
      statements.push(env.DB.prepare("DELETE FROM cloud_deletions WHERE user_id=? AND entity_type=? AND record_id=?").bind(userId, "customer", id));
    }
    for (const value of bookings) {
      if (!isRecord(value)) throw new Error("Invalid booking record");
      const id = requiredString(value.id, "booking id");
      const customerId = requiredString(value.customerId, "booking customer id");
      statements.push(env.DB.prepare("INSERT INTO cloud_bookings (user_id,id,customer_id,payload,updated_at) VALUES (?,?,?,?,?) ON CONFLICT(user_id,id) DO UPDATE SET customer_id=excluded.customer_id,payload=excluded.payload,updated_at=excluded.updated_at").bind(userId, id, customerId, JSON.stringify(value), now));
      statements.push(env.DB.prepare("DELETE FROM cloud_deletions WHERE user_id=? AND entity_type=? AND record_id=?").bind(userId, "booking", id));
    }
    for (const value of walks) {
      if (!isRecord(value)) throw new Error("Invalid walk record");
      const id = requiredString(value.id, "walk id");
      const customerId = requiredString(value.customerId, "walk customer id");
      const startedAt = isoOrNow(value.startedAt);
      const finishedAt = typeof value.finishedAt === "string" ? isoOrNow(value.finishedAt) : null;
      const payload = { ...value }; delete payload.route; delete payload.routeOffset;
      statements.push(env.DB.prepare("INSERT INTO cloud_walks (user_id,id,customer_id,started_at,finished_at,payload,updated_at) VALUES (?,?,?,?,?,?,?) ON CONFLICT(user_id,id) DO UPDATE SET customer_id=excluded.customer_id,started_at=excluded.started_at,finished_at=excluded.finished_at,payload=excluded.payload,updated_at=excluded.updated_at").bind(userId, id, customerId, startedAt, finishedAt, JSON.stringify(payload), now));
      statements.push(env.DB.prepare("DELETE FROM cloud_deletions WHERE user_id=? AND entity_type=? AND record_id=?").bind(userId, "walk", id));
      if (Array.isArray(value.route)) {
        if (value.route.length > 1000) throw new Error("A walk route exceeds the 1000 point batch limit");
        const routeOffset = value.routeOffset === undefined ? 0 : Number(value.routeOffset);
        if (!Number.isSafeInteger(routeOffset) || routeOffset < 0 || routeOffset > 1000000) throw new Error("Invalid GPS route offset");
        // Offset zero denotes a full route replacement, including an empty route.
        // Remove stale points before inserting the replacement snapshot.
        if (routeOffset === 0) {
          statements.push(env.DB.prepare("DELETE FROM cloud_route_points WHERE user_id=? AND walk_id=?").bind(userId,id));
        }
        for (let i=0;i<value.route.length;i++) {
          const point=value.route[i];
          validateRoutePoint(point);
          const recordedAt=typeof point.recordedAt==="string"?isoOrNow(point.recordedAt):null;
          statements.push(env.DB.prepare("INSERT INTO cloud_route_points (user_id,walk_id,point_index,latitude,longitude,accuracy,recorded_at) VALUES (?,?,?,?,?,?,?) ON CONFLICT(user_id,walk_id,point_index) DO UPDATE SET latitude=excluded.latitude,longitude=excluded.longitude,accuracy=excluded.accuracy,recorded_at=excluded.recorded_at").bind(userId,id,routeOffset+i,point.lat,point.lon,typeof point.accuracy==="number"?point.accuracy:null,recordedAt));
        }
      }
    }
    const addFinance=(items,kind)=>{
      for(const value of items){
        if(!isRecord(value))throw new Error(`Invalid ${kind} record`);
        const id=validateFinanceRecord(value,kind);
        statements.push(env.DB.prepare("INSERT INTO cloud_finance_records (user_id,id,record_type,occurred_at,payload,updated_at) VALUES (?,?,?,?,?,?) ON CONFLICT(user_id,id) DO UPDATE SET record_type=excluded.record_type,occurred_at=excluded.occurred_at,payload=excluded.payload,updated_at=excluded.updated_at").bind(userId,id,kind,isoOrNow(value.date),JSON.stringify(value),now));
        statements.push(env.DB.prepare("DELETE FROM cloud_deletions WHERE user_id=? AND entity_type=? AND record_id=?").bind(userId, kind, id));
      }
    };
    addFinance(payments,"payment"); addFinance(expenses,"expense");
    for (const item of deletions) {
      if (!isRecord(item)) throw new Error("Invalid deletion record");
      const entityType = requiredString(item.entityType, "deletion entity type");
      const id = requiredString(item.id, "deletion id");
      if (!["customer", "booking", "walk", "payment", "expense"].includes(entityType)) throw new Error("Unsupported deletion entity type");
      const table = entityType === "customer" ? "cloud_customers" : entityType === "booking" ? "cloud_bookings" : entityType === "walk" ? "cloud_walks" : "cloud_finance_records";
      const financeType = entityType === "payment" || entityType === "expense";
      const sql = financeType ? `DELETE FROM ${table} WHERE user_id=? AND id=? AND record_type=?` : `DELETE FROM ${table} WHERE user_id=? AND id=?`;
      statements.push(financeType ? env.DB.prepare(sql).bind(userId,id,entityType) : env.DB.prepare(sql).bind(userId,id));
      statements.push(env.DB.prepare("INSERT INTO cloud_deletions (user_id,entity_type,record_id,deleted_at) VALUES (?,?,?,?) ON CONFLICT(user_id,entity_type,record_id) DO UPDATE SET deleted_at=excluded.deleted_at").bind(userId,entityType,id,now));
    }
    for(let offset=0;offset<statements.length;offset+=100) await env.DB.batch(statements.slice(offset,offset+100));
    if (body.complete === true) {
      await env.DB.prepare("INSERT INTO sync_metadata (key,value,updated_at) VALUES (?,?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value,updated_at=excluded.updated_at").bind(`last_successful_sync:${userId}`,now,now).run();
    }
    return json({ok:true,complete:body.complete===true,accepted:{customers:customers.length,bookings:bookings.length,walks:walks.length,payments:payments.length,expenses:expenses.length,deletions:deletions.length},syncedAt:now});
  } catch(error) { return json({error:error instanceof Error?error.message:"Invalid sync request"},400); }
}

const DOJO_TIME_ZONE = "Asia/Kolkata";
// Keep the server-side missed cutoff aligned with WalkStatusEngine in Flutter.
function dojoSessionDeadlineEpoch(local, scheduledHour) {
  const deadlineHour = scheduledHour < 12 ? 11 : scheduledHour < 17 ? 17 : 22;
  return dojoLocalEpoch(local.year, local.month, local.day, deadlineHour, 0);
}
function dojoLocalParts(date) {
  const parts = new Intl.DateTimeFormat("en-GB", {
    timeZone: DOJO_TIME_ZONE, year: "numeric", month: "2-digit", day: "2-digit",
    hour: "2-digit", minute: "2-digit", second: "2-digit", hourCycle: "h23",
  }).formatToParts(date);
  return Object.fromEntries(parts.filter((part) => part.type !== "literal").map((part) => [part.type, Number(part.value)]));
}
function dojoLocalEpoch(year, month, day, hour, minute) {
  return Date.UTC(year, month - 1, day, hour, minute) - 330 * 60 * 1000;
}
function dojoParseDateTime(value) {
  if (typeof value !== "string") return NaN;
  const local = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::(\d{2})(?:\.(\d+))?)?$/.exec(value);
  if (local) return dojoLocalEpoch(Number(local[1]), Number(local[2]), Number(local[3]), Number(local[4]), Number(local[5])) + Number(local[6] ?? 0) * 1000;
  return Date.parse(value);
}
function dojoScheduleTimes(config, weekday, local) {
  const custom = Array.isArray(config.customTimes) ? config.customTimes.map(String) : [];
  const sunday = weekday === 7;
  const session = config.sundaySession ?? "off";
  let slots;
  if (sunday && session !== "off") {
    if (custom.length) {
      const split = Math.ceil(custom.length / 2);
      const morning = custom.slice(0, split), evening = custom.slice(split);
      if (session === "both") slots = custom;
      else if (session === "evening") slots = evening.length ? evening : [custom[custom.length - 1]];
      else slots = morning;
    } else if (session === "both") slots = config.walkSession === "both" ? [config.time, config.eveningTime] : [config.time];
    else if (session === "evening") slots = config.walkSession === "both" ? [config.eveningTime] : [config.time];
    else slots = [config.time];
  } else if (custom.length) slots = custom;
  else if (config.walkSession === "both") slots = [config.time, config.eveningTime].filter(Boolean);
  else slots = [config.time];
  const dateKey = `${local.year}-${String(local.month).padStart(2, "0")}-${String(local.day).padStart(2, "0")}`;
  const overrides = Array.isArray(config.scheduleOverrides) ? config.scheduleOverrides : [];
  return slots.map((slot) => {
    const override = overrides.find((item) => {
      const original = String(item.originalAt ?? "");
      return original.slice(0, 10) === dateKey && original.slice(11, 16) === String(slot).padStart(5, "0");
    });
    return override ? String(override.newAt ?? "").slice(11, 16) : slot;
  });
}
async function markScheduledWalksMissed(env, now = new Date(), scheduleDate = now) {
  const local = dojoLocalParts(scheduleDate);
  const todayEpoch = Date.UTC(local.year, local.month - 1, local.day);
  const weekday = new Date(todayEpoch).getUTCDay() || 7;
  const customersResult = await env.DB.prepare(
    "SELECT c.user_id,c.id,c.payload FROM cloud_customers c " +
    "WHERE NOT EXISTS (SELECT 1 FROM cloud_deletions d WHERE d.user_id=c.user_id AND d.entity_type='customer' AND d.record_id=c.id)"
  ).all();
  const bookingsResult = await env.DB.prepare(
    "SELECT b.user_id,b.customer_id,b.payload FROM cloud_bookings b " +
    "WHERE NOT EXISTS (SELECT 1 FROM cloud_deletions d WHERE d.user_id=b.user_id AND d.entity_type='booking' AND d.record_id=b.id)"
  ).all();
  const walksResult = await env.DB.prepare("SELECT user_id,id,payload,finished_at FROM cloud_walks").all();
  const deletedWalksResult = await env.DB.prepare(
    "SELECT user_id,record_id FROM cloud_deletions WHERE entity_type='walk'"
  ).all();
  const customersByUser = new Map(), bookingsByCustomer = new Map(), walksByUser = new Map();
  const usedWalkIdsByUser = new Map();
  for (const row of customersResult.results ?? []) {
    let payload; try { payload = JSON.parse(row.payload); } catch { continue; }
    if (payload.active !== true) continue;
    const key = row.user_id + "|" + row.id;
    customersByUser.set(key, { userId: row.user_id, id: row.id, payload });
  }
  for (const row of bookingsResult.results ?? []) {
    let payload; try { payload = JSON.parse(row.payload); } catch { continue; }
    const key = row.user_id + "|" + row.customer_id;
    if (!bookingsByCustomer.has(key)) bookingsByCustomer.set(key, []);
    bookingsByCustomer.get(key).push(payload);
  }
  for (const row of walksResult.results ?? []) {
    let payload; try { payload = JSON.parse(row.payload); } catch { continue; }
    const key = row.user_id + "|" + (payload.customerId ?? "");
    if (!walksByUser.has(key)) walksByUser.set(key, []);
    walksByUser.get(key).push({ id: row.id, payload, finishedAt: row.finished_at });
    if (!usedWalkIdsByUser.has(row.user_id)) usedWalkIdsByUser.set(row.user_id, new Set());
    usedWalkIdsByUser.get(row.user_id).add(String(row.id));
  }
  for (const row of deletedWalksResult.results ?? []) {
    if (!usedWalkIdsByUser.has(row.user_id)) usedWalkIdsByUser.set(row.user_id, new Set());
    usedWalkIdsByUser.get(row.user_id).add(String(row.record_id));
  }
  let created = 0;
  const nowIso = now.toISOString();
  for (const customer of customersByUser.values()) {
    const base = customer.payload;
    const key = customer.userId + "|" + customer.id;
    const customerBookings = bookingsByCustomer.get(key) ?? [];
    const configs = customerBookings.length
      ? customerBookings.filter((booking) => !booking.closedAt).map((booking) => ({
          ...base, ...booking, bookingId: booking.id ?? booking.bookingId ?? "",
        }))
      : [{ ...base, startDate: "2000-01-01T00:00:00.000Z", bookingId: base.bookingId ?? "" }];
    for (const config of configs) {
      const start = Date.parse(config.startDate ?? "");
      if (Number.isFinite(start)) { const startLocal = dojoLocalParts(new Date(start)); if (todayEpoch < Date.UTC(startLocal.year, startLocal.month - 1, startLocal.day)) continue; }
      const end = Date.parse(config.endDate ?? "");
      if (Number.isFinite(end)) { const endLocal = dojoLocalParts(new Date(end)); if (todayEpoch > Date.UTC(endLocal.year, endLocal.month - 1, endLocal.day)) continue; }
      if (!Array.isArray(config.days) || !config.days.map(Number).includes(weekday)) continue;
      for (const slot of dojoScheduleTimes(config, weekday, local)) {
        const match = /^(\d{1,2}):(\d{2})$/.exec(String(slot ?? ""));
        if (!match) continue;
        const hour = Number(match[1]), minute = Number(match[2]);
        if (hour < 0 || hour > 23 || minute < 0 || minute > 59) continue;
        const scheduledEpoch = dojoLocalEpoch(local.year, local.month, local.day, hour, minute);
        // The session deadline controls whether a not-yet-started walk is Missed.
        // The exact deadline remains startable; the next instant expires it.
        const cutoffEpoch = dojoSessionDeadlineEpoch(local, hour);
        if (now.getTime() <= cutoffEpoch) continue;
        const scheduledAt = new Date(scheduledEpoch).toISOString();
        const cutoffAt = new Date(cutoffEpoch).toISOString();
        const prior = walksByUser.get(key) ?? [];
        const bookingId = config.bookingId ?? "";
        const handled = prior.some((walk) => {
          const existingAt = dojoParseDateTime(walk.payload.scheduledAt);
          const existingBookingId = walk.payload.bookingId ?? "";
          const sameBooking = existingBookingId === bookingId ||
            (!existingBookingId && bookingId.startsWith("legacy-"));
          return sameBooking && Number.isFinite(existingAt) && existingAt === scheduledEpoch;
        });
        if (handled) continue;
        const idKey = customer.userId + "|" + customer.id + "|" + bookingId + "|" + String(scheduledEpoch);
        const usedIds = usedWalkIdsByUser.get(customer.userId) ?? new Set();
        let id = stableNumericWalkId(idKey);
        let suffix = Number(id.slice(1));
        while (usedIds.has(id)) {
          suffix = suffix >= 999999999 ? 1 : suffix + 1;
          id = "4" + String(suffix).padStart(9, "0");
        }
        const record = {
          id, customerId: customer.id, customerName: base.name ?? "",
          petName: config.petName ?? base.petName ?? "", bookingId,
          scheduledAt, startedAt: scheduledAt, finishedAt: cutoffAt,
          durationSeconds: 0, distanceMeters: 0, notes: "", route: [],
          customerUnavailable: false, unavailableReason: "", status: "missed",
          peeCount: 0, poopCount: 0,
        };
        const inserted = await env.DB.prepare(
          "INSERT OR IGNORE INTO cloud_walks (user_id,id,customer_id,started_at,finished_at,payload,updated_at) " +
          "SELECT ?,?,?,?,?,?,? WHERE NOT EXISTS (SELECT 1 FROM cloud_deletions WHERE user_id=? AND entity_type='walk' AND record_id=?)"
        ).bind(customer.userId, id, customer.id, scheduledAt, cutoffAt, JSON.stringify(record), nowIso, customer.userId, id).run();
        if (inserted.meta?.changes) {
          usedIds.add(id);
          usedWalkIdsByUser.set(customer.userId, usedIds);
          prior.push({ id, payload: record, finishedAt: cutoffAt });
          walksByUser.set(key, prior);
          created++;
        }
      }
    }
  }
  return { created, checkedAt: nowIso, timezone: DOJO_TIME_ZONE, startDeadlineMode: "session" };
}

export default {
  async scheduled(controller, env, ctx) {
    const now = new Date(controller.scheduledTime);
    const yesterday = new Date(now.getTime() - 24 * 60 * 60 * 1000);
    ctx.waitUntil(Promise.all([
      markScheduledWalksMissed(env, now, now),
      markScheduledWalksMissed(env, now, yesterday),
    ]));
  },
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method==="GET"&&url.pathname==="/health") return json({app:"DOJO WALK",status:"ok"});
    if (request.method === "GET" && url.pathname === "/setup") {
      const html = `<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>DOJO WALK — Owner setup</title><style>body{font:16px system-ui,sans-serif;background:#f4f5f7;color:#17202a;margin:0;padding:24px}.card{max-width:440px;margin:6vh auto;background:white;padding:24px;border-radius:16px;box-shadow:0 8px 32px #0001}h1{margin-top:0}label{display:block;margin:16px 0 6px;font-weight:600}input{box-sizing:border-box;width:100%;padding:12px;border:1px solid #bbc2ca;border-radius:8px;font:inherit}button{margin-top:20px;width:100%;padding:13px;background:#17202a;color:white;border:0;border-radius:8px;font:inherit;font-weight:700}#message{white-space:pre-wrap;margin-top:16px}</style></head><body><main class="card"><h1>DOJO WALK</h1><p>One-time owner account setup. Use this only after adding BOOTSTRAP_SECRET in Worker settings.</p><form id="setup"><label for="secret">Setup secret</label><input id="secret" type="password" autocomplete="off" required><label for="email">Owner email</label><input id="email" type="email" autocomplete="email" required><label for="password">Password (at least 12 characters)</label><input id="password" type="password" minlength="12" autocomplete="new-password" required><button type="submit">Create owner account</button></form><p id="message" role="status"></p></main><script>document.getElementById("setup").addEventListener("submit",async e=>{e.preventDefault();const secret=document.getElementById("secret"),email=document.getElementById("email"),password=document.getElementById("password"),message=document.getElementById("message");message.textContent="Creating account…";try{const response=await fetch("/v1/auth/setup",{method:"POST",headers:{"content-type":"application/json","x-setup-secret":secret.value},body:JSON.stringify({email:email.value,password:password.value})});const result=await response.json();if(!response.ok)throw new Error(result.error||"Setup failed");secret.value="";password.value="";message.textContent="Owner account created. Remove BOOTSTRAP_SECRET from Worker settings now. You can then sign in from the Android app.";e.target.querySelector("button").disabled=true;}catch(error){message.textContent=error.message||"Setup failed";}});</script></body></html>`;
      return new Response(html, {headers:{"content-type":"text/html; charset=utf-8","cache-control":"no-store","content-security-policy":"default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'self'; form-action 'self'; frame-ancestors 'none'"}});
    }
    if(request.method==="POST"&&url.pathname==="/v1/auth/setup"){
      if(!env.BOOTSTRAP_SECRET)return json({error:"Account setup is not configured"},503);
      const supplied=request.headers.get("x-setup-secret")??"";
      const a=new TextEncoder().encode(supplied),b=new TextEncoder().encode(env.BOOTSTRAP_SECRET);
      let diff=a.length^b.length;for(let i=0;i<Math.max(a.length,b.length);i++)diff|=(a[i]??0)^(b[i]??0);
      if(diff!==0)return json({error:"Unauthorized"},401);
      try{
        const body=await request.json();if(!isRecord(body))return json({error:"Invalid payload"},400);
        const email=requiredString(body.email,"email",254).toLowerCase();
        const password=requiredString(body.password,"password",128);
        if(!validEmail(email)||password.length<12)return json({error:"Use a valid email and a password with at least 12 characters"},400);
        const existing=await env.DB.prepare("SELECT COUNT(*) AS count FROM auth_users").first();
        if((existing?.count??0)>0)return json({error:"Initial account has already been created"},409);
        const salt=crypto.getRandomValues(new Uint8Array(16));
        const hash=await passwordHash(password,salt);
        const id="user_"+randomToken().slice(0,22);
        await env.DB.prepare("INSERT INTO auth_users (id,email,password_salt,password_hash,created_at) VALUES (?,?,?,?,?)").bind(id,email,toHex(salt),hash,new Date().toISOString()).run();
        return json({ok:true,message:"Owner account created. Remove BOOTSTRAP_SECRET after setup."},201);
      }catch(error){return json({error:error instanceof Error?error.message:"Setup failed"},400);}
    }
    if(request.method==="POST"&&url.pathname==="/v1/auth/login"){
      try{
        const body=await request.json();if(!isRecord(body))return json({error:"Invalid payload"},400);
        const email=requiredString(body.email,"email",254).toLowerCase();
        const password=requiredString(body.password,"password",128);
        const deviceId=requiredString(body.deviceId,"device id",128);
        const deviceName=requiredString(body.deviceName,"device name",100);
        if(!validEmail(email)||password.length<12)return json({error:"Invalid credentials"},401);

        // Durable D1-backed login throttling. Store only hashed bucket identifiers.
        const nowMs=Date.now(),windowMs=15*60*1000;
        await env.DB.prepare("DELETE FROM auth_login_attempts WHERE updated_at<?").bind(nowMs-24*60*60*1000).run();
        const sourceIp=request.headers.get("CF-Connecting-IP")??"unknown";
        const ipBucket="ip:"+await sha256(sourceIp);
        const accountBucket="account:"+await sha256(sourceIp+"|"+email);
        const bumpBucket=(key)=>env.DB.prepare(
          "INSERT INTO auth_login_attempts (bucket_key,window_started_at,attempts,updated_at) VALUES (?,?,1,?) " +
          "ON CONFLICT(bucket_key) DO UPDATE SET " +
          "attempts=CASE WHEN excluded.window_started_at-auth_login_attempts.window_started_at>=? THEN 1 ELSE auth_login_attempts.attempts+1 END, " +
          "window_started_at=CASE WHEN excluded.window_started_at-auth_login_attempts.window_started_at>=? THEN excluded.window_started_at ELSE auth_login_attempts.window_started_at END, " +
          "updated_at=excluded.updated_at"
        ).bind(key,nowMs,nowMs,windowMs,windowMs);
        await env.DB.batch([bumpBucket(ipBucket),bumpBucket(accountBucket)]);
        const [ipAttempts,accountAttempts]=await Promise.all([
          env.DB.prepare("SELECT attempts FROM auth_login_attempts WHERE bucket_key=?").bind(ipBucket).first(),
          env.DB.prepare("SELECT attempts FROM auth_login_attempts WHERE bucket_key=?").bind(accountBucket).first()
        ]);
        if((ipAttempts?.attempts??0)>30||(accountAttempts?.attempts??0)>8){
          return json({error:"Too many login attempts. Please wait 15 minutes and try again."},429);
        }

        const user=await env.DB.prepare("SELECT id,email,password_salt,password_hash FROM auth_users WHERE email=?").bind(email).first();
        const salt=user?fromHex(user.password_salt):new Uint8Array(16);
        const computed=await passwordHash(password,salt);
        const x=new TextEncoder().encode(computed),y=new TextEncoder().encode(user?.password_hash??"0".repeat(64));
        let diff=x.length^y.length;for(let i=0;i<Math.max(x.length,y.length);i++)diff|=(x[i]??0)^(y[i]??0);
        if(!user||diff!==0)return json({error:"Invalid credentials"},401);
        await env.DB.batch([
          env.DB.prepare("DELETE FROM auth_login_attempts WHERE bucket_key=?").bind(ipBucket),
          env.DB.prepare("DELETE FROM auth_login_attempts WHERE bucket_key=?").bind(accountBucket)
        ]);
        // Enforce one active device per account. Revoke every previous device
        // and session atomically with registering the device that just signed in.
        const now=new Date().toISOString(),expires=new Date(Date.now()+30*24*60*60*1000).toISOString();
        const token=randomToken(),sessionId="ses_"+randomToken().slice(0,22);
        await env.DB.batch([
          env.DB.prepare("UPDATE auth_sessions SET revoked_at=? WHERE user_id=? AND revoked_at IS NULL").bind(now,user.id),
          env.DB.prepare("UPDATE auth_devices SET revoked_at=? WHERE user_id=? AND revoked_at IS NULL").bind(now,user.id),
          env.DB.prepare("INSERT INTO auth_devices (user_id,device_id,device_name,created_at,last_seen_at,revoked_at) VALUES (?,?,?,?,?,NULL) ON CONFLICT(user_id,device_id) DO UPDATE SET device_name=excluded.device_name,last_seen_at=excluded.last_seen_at,revoked_at=NULL").bind(user.id,deviceId,deviceName,now,now),
          env.DB.prepare("INSERT INTO auth_sessions (id,user_id,device_id,token_hash,created_at,expires_at,revoked_at) VALUES (?,?,?,?,?,?,NULL)").bind(sessionId,user.id,deviceId,await sha256(token),now,expires)
        ]);
        return json({ok:true,token,expiresAt:expires,user:{id:user.id,email:user.email},device:{id:deviceId,name:deviceName}});
      }catch(error){return json({error:error instanceof Error?error.message:"Login failed"},400);}
    }
    if(request.method==="GET"&&url.pathname==="/v1/auth/me"){
      const header=request.headers.get("authorization")??"";
      const token=header.startsWith("Bearer ")?header.slice(7):"";
      if(token.length<30||token.length>200)return json({error:"Unauthorized",code:"UNAUTHORIZED"},401);
      const hash=await sha256(token);
      const row=await env.DB.prepare(
        "SELECT s.user_id,s.device_id,s.revoked_at AS session_revoked,s.expires_at,d.revoked_at AS device_revoked " +
        "FROM auth_sessions s LEFT JOIN auth_devices d ON d.user_id=s.user_id AND d.device_id=s.device_id WHERE s.token_hash=?"
      ).bind(hash).first();
      if(!row)return json({error:"Unauthorized",code:"UNAUTHORIZED"},401);
      if(row.session_revoked||row.device_revoked)return json({error:"This account was signed in on another device.",code:"SESSION_REPLACED"},401);
      if(row.expires_at<=new Date().toISOString())return json({error:"Session expired",code:"SESSION_EXPIRED"},401);
      const session=await authenticated(request,env);
      return session?json({ok:true,user:{id:session.user_id,email:session.email},device:{id:session.device_id}}):json({error:"Unauthorized",code:"UNAUTHORIZED"},401);
    }
    if(request.method==="GET"&&url.pathname==="/v1/auth/profile"){
      const session=await authenticated(request,env);if(!session)return json({error:"Unauthorized"},401);
      const profile=await env.DB.prepare("SELECT email,owner_name,phone FROM auth_users WHERE id=?").bind(session.user_id).first();
      if(!profile)return json({error:"Owner account not found"},404);
      return json({ok:true,profile:{email:profile.email,ownerName:profile.owner_name??"",phone:profile.phone??""}});
    }
    if(request.method==="POST"&&url.pathname==="/v1/auth/profile"){
      const session=await authenticated(request,env);if(!session)return json({error:"Unauthorized"},401);
      try{
        const body=await request.json();if(!isRecord(body))return json({error:"Invalid payload"},400);
        const ownerName=requiredString(body.ownerName,"owner name",100);
        const phone=typeof body.phone==="string"?body.phone.trim():"";
        const email=requiredString(body.email,"email",254).toLowerCase();
        const currentPassword=requiredString(body.currentPassword,"current password",128);
        if(!validEmail(email)||phone.length>20||!/^$|^[+0-9() -]{7,20}$/.test(phone))return json({error:"Enter a valid email and phone number"},400);
        const user=await env.DB.prepare("SELECT email,password_salt,password_hash FROM auth_users WHERE id=?").bind(session.user_id).first();
        if(!user)return json({error:"Owner account not found"},404);
        const computed=await passwordHash(currentPassword,fromHex(user.password_salt));
        const a=new TextEncoder().encode(computed),b=new TextEncoder().encode(user.password_hash);
        let diff=a.length^b.length;for(let i=0;i<Math.max(a.length,b.length);i++)diff|=(a[i]??0)^(b[i]??0);
        if(diff!==0)return json({error:"Current password is incorrect"},403);
        await env.DB.prepare("UPDATE auth_users SET email=?,owner_name=?,phone=? WHERE id=?").bind(email,ownerName,phone,session.user_id).run();
        return json({ok:true,profile:{email,ownerName,phone}});
      }catch(error){return json({error:error instanceof Error?error.message:"Profile update failed"},400);}
    }
    if(request.method==="POST"&&url.pathname==="/v1/auth/change-password"){
      const session=await authenticated(request,env);if(!session)return json({error:"Unauthorized"},401);
      try{
        const body=await request.json();if(!isRecord(body))return json({error:"Invalid payload"},400);
        const currentPassword=requiredString(body.currentPassword,"current password",128);
        const newPassword=requiredString(body.newPassword,"new password",128);
        if(newPassword.length<12)return json({error:"New password must contain at least 12 characters"},400);
        const user=await env.DB.prepare("SELECT password_salt,password_hash FROM auth_users WHERE id=?").bind(session.user_id).first();
        if(!user)return json({error:"Owner account not found"},404);
        const computed=await passwordHash(currentPassword,fromHex(user.password_salt));
        const a=new TextEncoder().encode(computed),b=new TextEncoder().encode(user.password_hash);
        let diff=a.length^b.length;for(let i=0;i<Math.max(a.length,b.length);i++)diff|=(a[i]??0)^(b[i]??0);
        if(diff!==0)return json({error:"Current password is incorrect"},403);
        const salt=crypto.getRandomValues(new Uint8Array(16));
        const hash=await passwordHash(newPassword,salt);
        await env.DB.prepare("UPDATE auth_users SET password_salt=?,password_hash=? WHERE id=?")
          .bind(toHex(salt),hash,session.user_id).run();
        return json({ok:true,message:"Password changed"});
      }catch(error){return json({error:error instanceof Error?error.message:"Password change failed"},400);}
    }
    if(request.method==="POST"&&url.pathname==="/v1/auth/logout"){
      const session=await authenticated(request,env);if(!session)return json({error:"Unauthorized"},401);
      await env.DB.prepare("UPDATE auth_sessions SET revoked_at=? WHERE id=?").bind(new Date().toISOString(),session.session_id).run();
      return json({ok:true});
    }
    if(request.method==="GET"&&url.pathname==="/v1/auth/devices"){
      const session=await authenticated(request,env);if(!session)return json({error:"Unauthorized"},401);
      const rows=await env.DB.prepare(
        "SELECT device_id,device_name,created_at,last_seen_at FROM auth_devices " +
        "WHERE user_id=? AND revoked_at IS NULL ORDER BY last_seen_at DESC"
      ).bind(session.user_id).all();
      return json({ok:true,currentDeviceId:session.device_id,devices:(rows.results??[]).map(row=>({
        id:row.device_id,name:row.device_name,createdAt:row.created_at,lastSeenAt:row.last_seen_at,
        current:row.device_id===session.device_id
      }))});
    }
    if(request.method==="POST"&&url.pathname==="/v1/auth/revoke-device"){
      const session=await authenticated(request,env);if(!session)return json({error:"Unauthorized"},401);
      try{
        const body=await request.json();if(!isRecord(body))return json({error:"Invalid payload"},400);
        const deviceId=requiredString(body.deviceId,"device id",128);
        if(deviceId===session.device_id)return json({error:"Use logout to sign out this device"},400);
        await env.DB.batch([
          env.DB.prepare("UPDATE auth_devices SET revoked_at=? WHERE user_id=? AND device_id=?").bind(new Date().toISOString(),session.user_id,deviceId),
          env.DB.prepare("UPDATE auth_sessions SET revoked_at=? WHERE user_id=? AND device_id=? AND revoked_at IS NULL").bind(new Date().toISOString(),session.user_id,deviceId)
        ]);
        return json({ok:true});
      }catch(error){return json({error:error instanceof Error?error.message:"Revoke failed"},400);}
    }
    if(request.method==="GET"&&url.pathname==="/v1/sync/status"){
      const session=await authenticated(request,env);if(!session)return json({error:"Unauthorized"},401);
      const [customers,bookings,walks,points,payments,expenses,deletionCount,lastSync]=await Promise.all([
        env.DB.prepare("SELECT COUNT(*) AS count FROM cloud_customers WHERE user_id=?").bind(session.user_id).first(),
        env.DB.prepare("SELECT COUNT(*) AS count FROM cloud_bookings WHERE user_id=?").bind(session.user_id).first(),
        env.DB.prepare("SELECT COUNT(*) AS count FROM cloud_walks WHERE user_id=?").bind(session.user_id).first(),
        env.DB.prepare("SELECT COUNT(*) AS count FROM cloud_route_points WHERE user_id=?").bind(session.user_id).first(),
        env.DB.prepare("SELECT COUNT(*) AS count FROM cloud_finance_records WHERE user_id=? AND record_type='payment'").bind(session.user_id).first(),
        env.DB.prepare("SELECT COUNT(*) AS count FROM cloud_finance_records WHERE user_id=? AND record_type='expense'").bind(session.user_id).first(),
        env.DB.prepare("SELECT COUNT(*) AS count FROM cloud_deletions WHERE user_id=?").bind(session.user_id).first(),
        env.DB.prepare("SELECT value FROM sync_metadata WHERE key=?").bind(`last_successful_sync:${session.user_id}`).first()
      ]);
      return json({ok:true,counts:{
        customers:customers?.count??0,bookings:bookings?.count??0,walks:walks?.count??0,routePoints:points?.count??0,
        payments:payments?.count??0,expenses:expenses?.count??0,deletions:deletionCount?.count??0
      },lastCompleteSync:lastSync?.value??null});
    }
    if(request.method==="GET"&&url.pathname==="/v1/sync/download"){
      const session=await authenticated(request,env);if(!session)return json({error:"Unauthorized"},401);
      try{
        const pageSize=100,routePageSize=5000;
        const decodeOffset=(name)=>{
          const raw=url.searchParams.get(name)??"0";
          const value=Number(raw);
          if(!Number.isSafeInteger(value)||value<0||value>10000000)throw new Error("Invalid download cursor");
          return value;
        };
        const offsets={
          customers:decodeOffset("customers"),bookings:decodeOffset("bookings"),
          walks:decodeOffset("walks"),finance:decodeOffset("finance"),
          routes:decodeOffset("routes"),deletions:decodeOffset("deletions")
        };
        const [customers,bookings,walkRows,financeRows,routeRows,deletionRows]=await Promise.all([
          env.DB.prepare("SELECT payload FROM cloud_customers WHERE user_id=? ORDER BY id LIMIT ? OFFSET ?").bind(session.user_id,pageSize,offsets.customers).all(),
          env.DB.prepare("SELECT payload FROM cloud_bookings WHERE user_id=? ORDER BY id LIMIT ? OFFSET ?").bind(session.user_id,pageSize,offsets.bookings).all(),
          env.DB.prepare("SELECT id,payload FROM cloud_walks WHERE user_id=? ORDER BY id LIMIT ? OFFSET ?").bind(session.user_id,pageSize,offsets.walks).all(),
          env.DB.prepare("SELECT record_type,payload FROM cloud_finance_records WHERE user_id=? ORDER BY id LIMIT ? OFFSET ?").bind(session.user_id,pageSize,offsets.finance).all(),
          env.DB.prepare("SELECT walk_id,point_index,latitude,longitude,accuracy,recorded_at FROM cloud_route_points WHERE user_id=? ORDER BY walk_id,point_index LIMIT ? OFFSET ?").bind(session.user_id,routePageSize,offsets.routes).all(),
          env.DB.prepare("SELECT entity_type,record_id,deleted_at FROM cloud_deletions WHERE user_id=? ORDER BY entity_type,record_id LIMIT ? OFFSET ?").bind(session.user_id,pageSize,offsets.deletions).all()
        ]);
        const walkItems=(walkRows.results??[]).map(row=>({id:row.id,...JSON.parse(row.payload),route:[]}));
        const payments=[],expenses=[];
        for(const row of financeRows.results??[]){
          const value=JSON.parse(row.payload);
          if(row.record_type==="payment")payments.push(value);
          else if(row.record_type==="expense")expenses.push(value);
        }
        const routePoints=(routeRows.results??[]).map(point=>({
          walkId:point.walk_id,pointIndex:point.point_index,
          lat:Number(point.latitude),lon:Number(point.longitude),
          ...(point.accuracy==null?{}:{accuracy:Number(point.accuracy)}),
          ...(point.recorded_at==null?{}:{recordedAt:point.recorded_at})
        }));
        const next={
          customers:offsets.customers+(customers.results??[]).length,
          bookings:offsets.bookings+(bookings.results??[]).length,
          walks:offsets.walks+(walkRows.results??[]).length,
          finance:offsets.finance+(financeRows.results??[]).length,
          routes:offsets.routes+(routeRows.results??[]).length,
          deletions:offsets.deletions+(deletionRows.results??[]).length
        };
        const hasMore=(customers.results??[]).length===pageSize||
          (bookings.results??[]).length===pageSize||(walkRows.results??[]).length===pageSize||
          (financeRows.results??[]).length===pageSize||(routeRows.results??[]).length===routePageSize || (deletionRows.results??[]).length===pageSize;
        return json({ok:true,customers:(customers.results??[]).map(row=>JSON.parse(row.payload)),
          bookings:(bookings.results??[]).map(row=>JSON.parse(row.payload)),walks:walkItems,payments,expenses,
          routePoints,deletions:(deletionRows.results??[]).map(row=>({entityType:row.entity_type,id:row.record_id,deletedAt:row.deleted_at})),nextCursor:hasMore?next:null,downloadedAt:new Date().toISOString()});
      }catch(error){return json({error:error instanceof Error?error.message:"Cloud download failed"},400);}
    }
    if(request.method==="POST"&&url.pathname==="/v1/sync"){
      const session=await authenticated(request,env);if(!session)return json({error:"Unauthorized"},401);
      return syncData(request,env,session.user_id);
    }
    if(url.pathname.startsWith("/v1/pricing")||url.pathname.startsWith("/v1/billing")){
      const session=await authenticated(request,env);if(!session)return json({error:"Unauthorized"},401);
      const billingResponse=await handleBillingRequest(request,env,session,url);
      if(billingResponse)return billingResponse;
    }
    return json({error:"Not found"},404);
  },
};
