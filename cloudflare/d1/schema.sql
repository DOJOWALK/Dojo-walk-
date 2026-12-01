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
