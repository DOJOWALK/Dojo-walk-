-- Tenant-isolated cloud records. Each authenticated owner can access only their own rows.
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
