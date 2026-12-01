-- Durable login throttling buckets. Keys are hashes; raw IP/email are never stored.
CREATE TABLE IF NOT EXISTS auth_login_attempts (
  bucket_key TEXT PRIMARY KEY,
  window_started_at INTEGER NOT NULL,
  attempts INTEGER NOT NULL DEFAULT 0,
  updated_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_auth_login_attempts_updated_at
  ON auth_login_attempts(updated_at);
