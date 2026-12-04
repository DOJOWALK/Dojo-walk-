const SYNC_COLLECTIONS = Object.freeze([
  "customers",
  "bookings",
  "walks",
  "payments",
  "expenses",
  "deletions",
]);

/**
 * Read optional sync collections without silently discarding malformed values.
 * Missing collections remain valid because the client sends one collection per
 * batch; explicitly supplied values must always be arrays.
 */
export function readSyncCollections(body) {
  const collections = {};
  for (const key of SYNC_COLLECTIONS) {
    if (!Object.prototype.hasOwnProperty.call(body, key)) {
      collections[key] = [];
      continue;
    }
    if (!Array.isArray(body[key])) {
      throw new Error(`Invalid ${key} collection`);
    }
    collections[key] = body[key];
  }
  return collections;
}
