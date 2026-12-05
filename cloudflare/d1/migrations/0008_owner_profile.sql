-- Owner-only contact details for the single DOJO WALK account.
-- Apply manually after migration 0002_auth.sql.
ALTER TABLE auth_users ADD COLUMN owner_name TEXT NOT NULL DEFAULT '';
ALTER TABLE auth_users ADD COLUMN phone TEXT NOT NULL DEFAULT '';
