CREATE TABLE IF NOT EXISTS cloud_bookings (
  user_id TEXT NOT NULL,
  id TEXT NOT NULL,
  customer_id TEXT NOT NULL,
  payload TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (user_id, id)
);
CREATE INDEX IF NOT EXISTS idx_cloud_bookings_customer
  ON cloud_bookings(user_id, customer_id);
