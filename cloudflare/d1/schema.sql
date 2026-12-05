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


-- Full-schema copy of migration 0007_billing_pricing.sql.
-- DOJO WALK billing and versioned pricing foundation.
-- All monetary columns are integer whole rupees; never use SQLite REAL for money.
-- Published pricing and financial history are append-only at the Worker API boundary.

CREATE TABLE IF NOT EXISTS cloud_pricing_versions (
  user_id TEXT NOT NULL,
  id TEXT NOT NULL,
  version_number INTEGER NOT NULL CHECK (version_number > 0),
  pricing_scope TEXT NOT NULL CHECK (pricing_scope IN ('monthly', 'temporary', 'standard_rate', 'sunday_addon')),
  status TEXT NOT NULL CHECK (status IN ('draft', 'scheduled', 'published', 'inactive')),
  effective_at TEXT NOT NULL,
  applies_to TEXT NOT NULL,
  payload TEXT NOT NULL,
  created_at TEXT NOT NULL,
  published_at TEXT,
  PRIMARY KEY (user_id, id),
  UNIQUE (user_id, pricing_scope, version_number),
  FOREIGN KEY (user_id) REFERENCES auth_users(id)
);

CREATE INDEX IF NOT EXISTS idx_cloud_pricing_effective
  ON cloud_pricing_versions(user_id, pricing_scope, status, effective_at);

CREATE TABLE IF NOT EXISTS cloud_discount_configs (
  user_id TEXT NOT NULL,
  id TEXT NOT NULL,
  status TEXT NOT NULL CHECK (status IN ('draft', 'active', 'inactive', 'scheduled')),
  effective_at TEXT NOT NULL,
  expires_at TEXT,
  payload TEXT NOT NULL,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (user_id, id),
  FOREIGN KEY (user_id) REFERENCES auth_users(id)
);

CREATE INDEX IF NOT EXISTS idx_cloud_discount_active
  ON cloud_discount_configs(user_id, status, effective_at, expires_at);

CREATE TABLE IF NOT EXISTS cloud_bills (
  user_id TEXT NOT NULL,
  id TEXT NOT NULL,
  customer_id TEXT NOT NULL,
  booking_id TEXT,
  invoice_number TEXT NOT NULL,
  billing_period_start TEXT NOT NULL,
  billing_period_end TEXT NOT NULL,
  invoice_date TEXT NOT NULL,
  due_date TEXT,
  billing_status TEXT NOT NULL CHECK (billing_status IN (
    'draft', 'generated', 'pending', 'partially_paid', 'paid',
    'overdue', 'cancelled', 'refunded'
  )),
  payment_status TEXT NOT NULL CHECK (payment_status IN (
    'unpaid', 'partially_paid', 'paid', 'overpaid_review',
    'partially_refunded', 'refunded'
  )),
  original_amount_rupees INTEGER NOT NULL CHECK (original_amount_rupees >= 0),
  sunday_addon_rupees INTEGER NOT NULL DEFAULT 0 CHECK (sunday_addon_rupees >= 0),
  discount_rupees INTEGER NOT NULL DEFAULT 0 CHECK (discount_rupees >= 0),
  final_amount_rupees INTEGER NOT NULL CHECK (final_amount_rupees >= 0),
  received_amount_rupees INTEGER NOT NULL DEFAULT 0 CHECK (received_amount_rupees >= 0),
  outstanding_amount_rupees INTEGER NOT NULL DEFAULT 0 CHECK (outstanding_amount_rupees >= 0),
  pricing_version_id TEXT NOT NULL,
  payload TEXT NOT NULL,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (user_id, id),
  UNIQUE (user_id, invoice_number),
  FOREIGN KEY (user_id) REFERENCES auth_users(id),
  FOREIGN KEY (user_id, pricing_version_id)
    REFERENCES cloud_pricing_versions(user_id, id)
);

CREATE INDEX IF NOT EXISTS idx_cloud_bills_customer_period
  ON cloud_bills(user_id, customer_id, billing_period_start, billing_period_end);
CREATE INDEX IF NOT EXISTS idx_cloud_bills_status_due
  ON cloud_bills(user_id, billing_status, due_date);
CREATE INDEX IF NOT EXISTS idx_cloud_bills_booking
  ON cloud_bills(user_id, booking_id);

-- A payment is a separate immutable transaction, never an editable balance field.
CREATE TABLE IF NOT EXISTS cloud_billing_payments (
  user_id TEXT NOT NULL,
  id TEXT NOT NULL,
  bill_id TEXT NOT NULL,
  customer_id TEXT NOT NULL,
  amount_rupees INTEGER NOT NULL CHECK (amount_rupees > 0),
  payment_method TEXT NOT NULL CHECK (payment_method IN ('cash', 'upi', 'other')),
  cash_amount_rupees INTEGER NOT NULL DEFAULT 0 CHECK (cash_amount_rupees >= 0),
  upi_amount_rupees INTEGER NOT NULL DEFAULT 0 CHECK (upi_amount_rupees >= 0),
  reference TEXT,
  paid_at TEXT NOT NULL,
  idempotency_key TEXT NOT NULL,
  payload TEXT NOT NULL,
  created_at TEXT NOT NULL,
  PRIMARY KEY (user_id, id),
  UNIQUE (user_id, idempotency_key),
  FOREIGN KEY (user_id, bill_id) REFERENCES cloud_bills(user_id, id),
  FOREIGN KEY (user_id) REFERENCES auth_users(id),
  CHECK (cash_amount_rupees + upi_amount_rupees <= amount_rupees)
);

CREATE INDEX IF NOT EXISTS idx_cloud_billing_payments_bill
  ON cloud_billing_payments(user_id, bill_id, paid_at);
CREATE INDEX IF NOT EXISTS idx_cloud_billing_payments_customer
  ON cloud_billing_payments(user_id, customer_id, paid_at);

CREATE TRIGGER IF NOT EXISTS trg_billing_payments_no_update
BEFORE UPDATE ON cloud_billing_payments
BEGIN
  SELECT RAISE(ABORT, 'Billing payment transactions are immutable');
END;

CREATE TRIGGER IF NOT EXISTS trg_billing_payments_no_delete
BEFORE DELETE ON cloud_billing_payments
BEGIN
  SELECT RAISE(ABORT, 'Billing payment transactions are immutable');
END;

-- Corrections, reversals and refunds are represented as signed adjustment rows.
CREATE TABLE IF NOT EXISTS cloud_billing_adjustments (
  user_id TEXT NOT NULL,
  id TEXT NOT NULL,
  bill_id TEXT NOT NULL,
  adjustment_type TEXT NOT NULL CHECK (adjustment_type IN ('credit', 'debit', 'refund', 'reversal')),
  amount_rupees INTEGER NOT NULL CHECK (amount_rupees > 0),
  reason TEXT NOT NULL,
  idempotency_key TEXT NOT NULL,
  payload TEXT NOT NULL,
  created_at TEXT NOT NULL,
  PRIMARY KEY (user_id, id),
  UNIQUE (user_id, idempotency_key),
  FOREIGN KEY (user_id, bill_id) REFERENCES cloud_bills(user_id, id),
  FOREIGN KEY (user_id) REFERENCES auth_users(id)
);

CREATE INDEX IF NOT EXISTS idx_cloud_billing_adjustments_bill
  ON cloud_billing_adjustments(user_id, bill_id, created_at);

CREATE TRIGGER IF NOT EXISTS trg_billing_adjustments_no_update
BEFORE UPDATE ON cloud_billing_adjustments
BEGIN
  SELECT RAISE(ABORT, 'Billing adjustments are immutable');
END;

CREATE TRIGGER IF NOT EXISTS trg_billing_adjustments_no_delete
BEFORE DELETE ON cloud_billing_adjustments
BEGIN
  SELECT RAISE(ABORT, 'Billing adjustments are immutable');
END;

CREATE TABLE IF NOT EXISTS cloud_coupon_redemptions (
  user_id TEXT NOT NULL,
  id TEXT NOT NULL,
  coupon_code TEXT NOT NULL,
  customer_id TEXT NOT NULL,
  bill_id TEXT NOT NULL,
  discount_rupees INTEGER NOT NULL CHECK (discount_rupees >= 0),
  redeemed_at TEXT NOT NULL,
  PRIMARY KEY (user_id, id),
  UNIQUE (user_id, bill_id, coupon_code),
  FOREIGN KEY (user_id, bill_id) REFERENCES cloud_bills(user_id, id),
  FOREIGN KEY (user_id) REFERENCES auth_users(id)
);

CREATE INDEX IF NOT EXISTS idx_cloud_coupon_usage
  ON cloud_coupon_redemptions(user_id, coupon_code, redeemed_at);


-- Full-schema copy of migration 0007_billing_pricing.sql.
-- DOJO WALK billing and versioned pricing foundation.
-- All monetary columns are integer whole rupees; never use SQLite REAL for money.
-- Published pricing and financial history are append-only at the Worker API boundary.

CREATE TABLE IF NOT EXISTS cloud_pricing_versions (
  user_id TEXT NOT NULL,
  id TEXT NOT NULL,
  version_number INTEGER NOT NULL CHECK (version_number > 0),
  pricing_scope TEXT NOT NULL CHECK (pricing_scope IN ('monthly', 'temporary', 'standard_rate', 'sunday_addon')),
  status TEXT NOT NULL CHECK (status IN ('draft', 'scheduled', 'published', 'inactive')),
  effective_at TEXT NOT NULL,
  applies_to TEXT NOT NULL,
  payload TEXT NOT NULL,
  created_at TEXT NOT NULL,
  published_at TEXT,
  PRIMARY KEY (user_id, id),
  UNIQUE (user_id, pricing_scope, version_number),
  FOREIGN KEY (user_id) REFERENCES auth_users(id)
);

CREATE INDEX IF NOT EXISTS idx_cloud_pricing_effective
  ON cloud_pricing_versions(user_id, pricing_scope, status, effective_at);

CREATE TABLE IF NOT EXISTS cloud_discount_configs (
  user_id TEXT NOT NULL,
  id TEXT NOT NULL,
  status TEXT NOT NULL CHECK (status IN ('draft', 'active', 'inactive', 'scheduled')),
  effective_at TEXT NOT NULL,
  expires_at TEXT,
  payload TEXT NOT NULL,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (user_id, id),
  FOREIGN KEY (user_id) REFERENCES auth_users(id)
);

CREATE INDEX IF NOT EXISTS idx_cloud_discount_active
  ON cloud_discount_configs(user_id, status, effective_at, expires_at);

CREATE TABLE IF NOT EXISTS cloud_bills (
  user_id TEXT NOT NULL,
  id TEXT NOT NULL,
  customer_id TEXT NOT NULL,
  booking_id TEXT,
  invoice_number TEXT NOT NULL,
  billing_period_start TEXT NOT NULL,
  billing_period_end TEXT NOT NULL,
  invoice_date TEXT NOT NULL,
  due_date TEXT,
  billing_status TEXT NOT NULL CHECK (billing_status IN (
    'draft', 'generated', 'pending', 'partially_paid', 'paid',
    'overdue', 'cancelled', 'refunded'
  )),
  payment_status TEXT NOT NULL CHECK (payment_status IN (
    'unpaid', 'partially_paid', 'paid', 'overpaid_review',
    'partially_refunded', 'refunded'
  )),
  original_amount_rupees INTEGER NOT NULL CHECK (original_amount_rupees >= 0),
  sunday_addon_rupees INTEGER NOT NULL DEFAULT 0 CHECK (sunday_addon_rupees >= 0),
  discount_rupees INTEGER NOT NULL DEFAULT 0 CHECK (discount_rupees >= 0),
  final_amount_rupees INTEGER NOT NULL CHECK (final_amount_rupees >= 0),
  received_amount_rupees INTEGER NOT NULL DEFAULT 0 CHECK (received_amount_rupees >= 0),
  outstanding_amount_rupees INTEGER NOT NULL DEFAULT 0 CHECK (outstanding_amount_rupees >= 0),
  pricing_version_id TEXT NOT NULL,
  payload TEXT NOT NULL,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (user_id, id),
  UNIQUE (user_id, invoice_number),
  FOREIGN KEY (user_id) REFERENCES auth_users(id),
  FOREIGN KEY (user_id, pricing_version_id)
    REFERENCES cloud_pricing_versions(user_id, id)
);

CREATE INDEX IF NOT EXISTS idx_cloud_bills_customer_period
  ON cloud_bills(user_id, customer_id, billing_period_start, billing_period_end);
CREATE INDEX IF NOT EXISTS idx_cloud_bills_status_due
  ON cloud_bills(user_id, billing_status, due_date);
CREATE INDEX IF NOT EXISTS idx_cloud_bills_booking
  ON cloud_bills(user_id, booking_id);

-- A payment is a separate immutable transaction, never an editable balance field.
CREATE TABLE IF NOT EXISTS cloud_billing_payments (
  user_id TEXT NOT NULL,
  id TEXT NOT NULL,
  bill_id TEXT NOT NULL,
  customer_id TEXT NOT NULL,
  amount_rupees INTEGER NOT NULL CHECK (amount_rupees > 0),
  payment_method TEXT NOT NULL CHECK (payment_method IN ('cash', 'upi', 'other')),
  cash_amount_rupees INTEGER NOT NULL DEFAULT 0 CHECK (cash_amount_rupees >= 0),
  upi_amount_rupees INTEGER NOT NULL DEFAULT 0 CHECK (upi_amount_rupees >= 0),
  reference TEXT,
  paid_at TEXT NOT NULL,
  idempotency_key TEXT NOT NULL,
  payload TEXT NOT NULL,
  created_at TEXT NOT NULL,
  PRIMARY KEY (user_id, id),
  UNIQUE (user_id, idempotency_key),
  FOREIGN KEY (user_id, bill_id) REFERENCES cloud_bills(user_id, id),
  FOREIGN KEY (user_id) REFERENCES auth_users(id),
  CHECK (cash_amount_rupees + upi_amount_rupees <= amount_rupees)
);

CREATE INDEX IF NOT EXISTS idx_cloud_billing_payments_bill
  ON cloud_billing_payments(user_id, bill_id, paid_at);
CREATE INDEX IF NOT EXISTS idx_cloud_billing_payments_customer
  ON cloud_billing_payments(user_id, customer_id, paid_at);

CREATE TRIGGER IF NOT EXISTS trg_billing_payments_no_update
BEFORE UPDATE ON cloud_billing_payments
BEGIN
  SELECT RAISE(ABORT, 'Billing payment transactions are immutable');
END;

CREATE TRIGGER IF NOT EXISTS trg_billing_payments_no_delete
BEFORE DELETE ON cloud_billing_payments
BEGIN
  SELECT RAISE(ABORT, 'Billing payment transactions are immutable');
END;

-- Corrections, reversals and refunds are represented as signed adjustment rows.
CREATE TABLE IF NOT EXISTS cloud_billing_adjustments (
  user_id TEXT NOT NULL,
  id TEXT NOT NULL,
  bill_id TEXT NOT NULL,
  adjustment_type TEXT NOT NULL CHECK (adjustment_type IN ('credit', 'debit', 'refund', 'reversal')),
  amount_rupees INTEGER NOT NULL CHECK (amount_rupees > 0),
  reason TEXT NOT NULL,
  idempotency_key TEXT NOT NULL,
  payload TEXT NOT NULL,
  created_at TEXT NOT NULL,
  PRIMARY KEY (user_id, id),
  UNIQUE (user_id, idempotency_key),
  FOREIGN KEY (user_id, bill_id) REFERENCES cloud_bills(user_id, id),
  FOREIGN KEY (user_id) REFERENCES auth_users(id)
);

CREATE INDEX IF NOT EXISTS idx_cloud_billing_adjustments_bill
  ON cloud_billing_adjustments(user_id, bill_id, created_at);

CREATE TRIGGER IF NOT EXISTS trg_billing_adjustments_no_update
BEFORE UPDATE ON cloud_billing_adjustments
BEGIN
  SELECT RAISE(ABORT, 'Billing adjustments are immutable');
END;

CREATE TRIGGER IF NOT EXISTS trg_billing_adjustments_no_delete
BEFORE DELETE ON cloud_billing_adjustments
BEGIN
  SELECT RAISE(ABORT, 'Billing adjustments are immutable');
END;

CREATE TABLE IF NOT EXISTS cloud_coupon_redemptions (
  user_id TEXT NOT NULL,
  id TEXT NOT NULL,
  coupon_code TEXT NOT NULL,
  customer_id TEXT NOT NULL,
  bill_id TEXT NOT NULL,
  discount_rupees INTEGER NOT NULL CHECK (discount_rupees >= 0),
  redeemed_at TEXT NOT NULL,
  PRIMARY KEY (user_id, id),
  UNIQUE (user_id, bill_id, coupon_code),
  FOREIGN KEY (user_id, bill_id) REFERENCES cloud_bills(user_id, id),
  FOREIGN KEY (user_id) REFERENCES auth_users(id)
);

CREATE INDEX IF NOT EXISTS idx_cloud_coupon_usage
  ON cloud_coupon_redemptions(user_id, coupon_code, redeemed_at);

-- Customer/booking billing-cycle state is separate from immutable bill snapshots.
CREATE TABLE IF NOT EXISTS cloud_billing_profiles (
  user_id TEXT NOT NULL,
  id TEXT NOT NULL,
  customer_id TEXT NOT NULL,
  booking_id TEXT NOT NULL,
  joining_date TEXT NOT NULL,
  anchor_day INTEGER NOT NULL CHECK (anchor_day BETWEEN 1 AND 31),
  billing_cycle TEXT NOT NULL CHECK (billing_cycle IN ('monthly', 'one_time')),
  next_billing_date TEXT,
  due_arrangement TEXT NOT NULL DEFAULT 'custom',
  due_date TEXT,
  sunday_addon_enabled INTEGER NOT NULL DEFAULT 0 CHECK (sunday_addon_enabled IN (0, 1)),
  sunday_addon_snapshot TEXT NOT NULL DEFAULT '{}',
  status TEXT NOT NULL CHECK (status IN ('active', 'paused', 'closed')),
  payload TEXT NOT NULL,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (user_id, id),
  UNIQUE (user_id, booking_id),
  FOREIGN KEY (user_id) REFERENCES auth_users(id)
);

CREATE INDEX IF NOT EXISTS idx_cloud_billing_profiles_next_date
  ON cloud_billing_profiles(user_id, status, next_billing_date);

CREATE TABLE IF NOT EXISTS cloud_coupons (
  user_id TEXT NOT NULL,
  id TEXT NOT NULL,
  code TEXT NOT NULL,
  discount_type TEXT NOT NULL CHECK (discount_type IN ('percentage', 'fixed')),
  discount_value INTEGER NOT NULL CHECK (discount_value > 0),
  maximum_discount_rupees INTEGER CHECK (maximum_discount_rupees IS NULL OR maximum_discount_rupees >= 0),
  minimum_bill_rupees INTEGER NOT NULL DEFAULT 0 CHECK (minimum_bill_rupees >= 0),
  starts_at TEXT NOT NULL,
  expires_at TEXT,
  usage_limit INTEGER CHECK (usage_limit IS NULL OR usage_limit > 0),
  per_customer_limit INTEGER CHECK (per_customer_limit IS NULL OR per_customer_limit > 0),
  status TEXT NOT NULL CHECK (status IN ('draft', 'active', 'inactive', 'scheduled', 'expired')),
  eligibility_payload TEXT NOT NULL,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (user_id, id),
  UNIQUE (user_id, code),
  FOREIGN KEY (user_id) REFERENCES auth_users(id)
);

CREATE INDEX IF NOT EXISTS idx_cloud_coupons_status_dates
  ON cloud_coupons(user_id, status, starts_at, expires_at);

CREATE TABLE IF NOT EXISTS cloud_admin_audit_events (
  user_id TEXT NOT NULL,
  id TEXT NOT NULL,
  entity_type TEXT NOT NULL,
  entity_id TEXT NOT NULL,
  action TEXT NOT NULL,
  reason TEXT,
  before_payload TEXT,
  after_payload TEXT,
  occurred_at TEXT NOT NULL,
  PRIMARY KEY (user_id, id),
  FOREIGN KEY (user_id) REFERENCES auth_users(id)
);

CREATE INDEX IF NOT EXISTS idx_cloud_admin_audit_entity
  ON cloud_admin_audit_events(user_id, entity_type, entity_id, occurred_at);
