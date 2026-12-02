-- DOJO WALK Cloudflare D1 schema (R2-free baseline)
-- Applied to database: dojo-walk-main
-- This schema stores structured records and GPS points in D1.
-- Do not delete local data until a future authenticated sync API confirms writes.

PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS customers (
  id TEXT PRIMARY KEY,
  payload TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS walks (
  id TEXT PRIMARY KEY,
  customer_id TEXT NOT NULL,
  started_at TEXT NOT NULL,
  finished_at TEXT,
  payload TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_walks_customer_started
  ON walks(customer_id, started_at);
CREATE INDEX IF NOT EXISTS idx_walks_started
  ON walks(started_at);

CREATE TABLE IF NOT EXISTS route_points (
  walk_id TEXT NOT NULL,
  point_index INTEGER NOT NULL,
  latitude REAL NOT NULL,
  longitude REAL NOT NULL,
  accuracy REAL,
  recorded_at TEXT,
  PRIMARY KEY (walk_id, point_index),
  FOREIGN KEY (walk_id) REFERENCES walks(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS finance_records (
  id TEXT PRIMARY KEY,
  record_type TEXT NOT NULL CHECK (record_type IN ('payment', 'expense')),
  occurred_at TEXT NOT NULL,
  payload TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS sync_metadata (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL,
  updated_at TEXT NOT NULL
);


-- Account and device authentication (also available as migration 0002_auth.sql).
CREATE TABLE IF NOT EXISTS auth_users (
  id TEXT PRIMARY KEY,
  email TEXT NOT NULL UNIQUE COLLATE NOCASE,
  password_salt TEXT NOT NULL,
  password_hash TEXT NOT NULL,
  created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS auth_devices (
  user_id TEXT NOT NULL,
  device_id TEXT NOT NULL,
  device_name TEXT NOT NULL,
  created_at TEXT NOT NULL,
  last_seen_at TEXT NOT NULL,
  revoked_at TEXT,
  PRIMARY KEY (user_id, device_id),
  FOREIGN KEY (user_id) REFERENCES auth_users(id)
);

CREATE TABLE IF NOT EXISTS auth_sessions (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  device_id TEXT NOT NULL,
  token_hash TEXT NOT NULL UNIQUE,
  created_at TEXT NOT NULL,
  expires_at TEXT NOT NULL,
  revoked_at TEXT,
  FOREIGN KEY (user_id, device_id) REFERENCES auth_devices(user_id, device_id)
);
CREATE INDEX IF NOT EXISTS idx_auth_sessions_token ON auth_sessions(token_hash);
CREATE INDEX IF NOT EXISTS idx_auth_sessions_user ON auth_sessions(user_id, expires_at);

-- Per-account isolated application data (migration 0003_tenant_isolation.sql).
CREATE TABLE IF NOT EXISTS cloud_customers (
  user_id TEXT NOT NULL,
  id TEXT NOT NULL,
  payload TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (user_id, id),
  FOREIGN KEY (user_id) REFERENCES auth_users(id)
);
CREATE TABLE IF NOT EXISTS cloud_walks (
  user_id TEXT NOT NULL,
  id TEXT NOT NULL,
  customer_id TEXT NOT NULL,
  started_at TEXT NOT NULL,
  finished_at TEXT,
  payload TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (user_id, id),
  FOREIGN KEY (user_id) REFERENCES auth_users(id)
);
CREATE INDEX IF NOT EXISTS idx_cloud_walks_owner_customer_started
  ON cloud_walks(user_id, customer_id, started_at);
CREATE TABLE IF NOT EXISTS cloud_route_points (
  user_id TEXT NOT NULL,
  walk_id TEXT NOT NULL,
  point_index INTEGER NOT NULL,
  latitude REAL NOT NULL,
  longitude REAL NOT NULL,
  accuracy REAL,
  recorded_at TEXT,
  PRIMARY KEY (user_id, walk_id, point_index),
  FOREIGN KEY (user_id, walk_id) REFERENCES cloud_walks(user_id, id) ON DELETE CASCADE
);
CREATE TABLE IF NOT EXISTS cloud_finance_records (
  user_id TEXT NOT NULL,
  id TEXT NOT NULL,
  record_type TEXT NOT NULL CHECK (record_type IN ('payment', 'expense')),
  occurred_at TEXT NOT NULL,
  payload TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (user_id, id),
  FOREIGN KEY (user_id) REFERENCES auth_users(id)
);
CREATE INDEX IF NOT EXISTS idx_cloud_finance_owner_type_date
  ON cloud_finance_records(user_id, record_type, occurred_at);


-- Durable login throttling buckets. Keys are hashes; raw IP/email are never stored.
CREATE TABLE IF NOT EXISTS auth_login_attempts (
  bucket_key TEXT PRIMARY KEY,
  window_started_at INTEGER NOT NULL,
  attempts INTEGER NOT NULL DEFAULT 0,
  updated_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_auth_login_attempts_updated_at
  ON auth_login_attempts(updated_at);


-- Durable, account-scoped deletion markers for cross-device delete propagation.
CREATE TABLE IF NOT EXISTS cloud_deletions (
  user_id TEXT NOT NULL,
  entity_type TEXT NOT NULL CHECK (entity_type IN ('customer', 'booking', 'walk', 'payment', 'expense')),
  record_id TEXT NOT NULL,
  deleted_at TEXT NOT NULL,
  PRIMARY KEY (user_id, entity_type, record_id),
  FOREIGN KEY (user_id) REFERENCES auth_users(id)
);
CREATE INDEX IF NOT EXISTS idx_cloud_deletions_owner_deleted
  ON cloud_deletions(user_id, deleted_at);
