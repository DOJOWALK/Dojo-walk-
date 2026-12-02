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
