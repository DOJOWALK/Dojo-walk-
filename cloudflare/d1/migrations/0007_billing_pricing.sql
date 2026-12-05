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
  idempotency_key TEXT NOT NULL,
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
  adjustment_delta_rupees INTEGER NOT NULL DEFAULT 0,
  refunded_amount_rupees INTEGER NOT NULL DEFAULT 0 CHECK (refunded_amount_rupees >= 0),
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

CREATE UNIQUE INDEX IF NOT EXISTS idx_cloud_bills_idempotency
  ON cloud_bills(user_id, idempotency_key);

CREATE INDEX IF NOT EXISTS idx_cloud_bills_customer_period
  ON cloud_bills(user_id, customer_id, billing_period_start, billing_period_end);
CREATE INDEX IF NOT EXISTS idx_cloud_bills_status_due
  ON cloud_bills(user_id, billing_status, due_date);
CREATE INDEX IF NOT EXISTS idx_cloud_bills_booking
  ON cloud_bills(user_id, booking_id);
CREATE UNIQUE INDEX IF NOT EXISTS idx_cloud_bills_booking_period_unique
  ON cloud_bills(user_id, booking_id, billing_period_start, billing_period_end)
  WHERE booking_id IS NOT NULL;

-- A payment is a separate immutable transaction, never an editable balance field.
CREATE TABLE IF NOT EXISTS cloud_billing_payments (
  user_id TEXT NOT NULL,
  id TEXT NOT NULL,
  bill_id TEXT NOT NULL,
  customer_id TEXT NOT NULL,
  amount_rupees INTEGER NOT NULL CHECK (amount_rupees > 0),
  payment_method TEXT NOT NULL CHECK (payment_method IN ('cash', 'upi', 'cash_upi', 'other')),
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

-- Published price versions cannot be edited or removed; a new version supersedes them.
CREATE TRIGGER IF NOT EXISTS trg_published_pricing_no_update
BEFORE UPDATE ON cloud_pricing_versions
WHEN OLD.status IN ('published', 'inactive')
BEGIN
  SELECT RAISE(ABORT, 'Published pricing versions are immutable');
END;

CREATE TRIGGER IF NOT EXISTS trg_published_pricing_no_delete
BEFORE DELETE ON cloud_pricing_versions
WHEN OLD.status IN ('published', 'inactive')
BEGIN
  SELECT RAISE(ABORT, 'Published pricing versions are immutable');
END;

-- Bill identity and pricing snapshot are immutable after insertion.
-- Status, received/outstanding totals and updated_at may change through audited Worker actions.
CREATE TRIGGER IF NOT EXISTS trg_cloud_bills_snapshot_immutable
BEFORE UPDATE ON cloud_bills
WHEN OLD.customer_id IS NOT NEW.customer_id
  OR OLD.booking_id IS NOT NEW.booking_id
  OR OLD.invoice_number IS NOT NEW.invoice_number
  OR OLD.idempotency_key IS NOT NEW.idempotency_key
  OR OLD.billing_period_start IS NOT NEW.billing_period_start
  OR OLD.billing_period_end IS NOT NEW.billing_period_end
  OR OLD.invoice_date IS NOT NEW.invoice_date
  OR OLD.original_amount_rupees IS NOT NEW.original_amount_rupees
  OR OLD.sunday_addon_rupees IS NOT NEW.sunday_addon_rupees
  OR OLD.discount_rupees IS NOT NEW.discount_rupees
  OR OLD.final_amount_rupees IS NOT NEW.final_amount_rupees
  OR OLD.pricing_version_id IS NOT NEW.pricing_version_id
  OR OLD.payload IS NOT NEW.payload
BEGIN
  SELECT RAISE(ABORT, 'Historical bill pricing snapshot is immutable');
END;

CREATE TRIGGER IF NOT EXISTS trg_cloud_bills_no_delete
BEFORE DELETE ON cloud_bills
BEGIN
  SELECT RAISE(ABORT, 'Historical bills cannot be deleted');
END;

CREATE TRIGGER IF NOT EXISTS trg_coupon_redemptions_no_update
BEFORE UPDATE ON cloud_coupon_redemptions
BEGIN
  SELECT RAISE(ABORT, 'Coupon redemption records are immutable');
END;

CREATE TRIGGER IF NOT EXISTS trg_coupon_redemptions_no_delete
BEFORE DELETE ON cloud_coupon_redemptions
BEGIN
  SELECT RAISE(ABORT, 'Coupon redemption records are immutable');
END;

CREATE TRIGGER IF NOT EXISTS trg_admin_audit_no_update
BEFORE UPDATE ON cloud_admin_audit_events
BEGIN
  SELECT RAISE(ABORT, 'Admin audit records are immutable');
END;

CREATE TRIGGER IF NOT EXISTS trg_admin_audit_no_delete
BEFORE DELETE ON cloud_admin_audit_events
BEGIN
  SELECT RAISE(ABORT, 'Admin audit records are immutable');
END;

CREATE TABLE IF NOT EXISTS cloud_billing_holidays (
  user_id TEXT NOT NULL,
  id TEXT NOT NULL,
  holiday_date TEXT NOT NULL,
  name TEXT NOT NULL,
  reason TEXT,
  holiday_type TEXT NOT NULL CHECK (holiday_type IN ('additional', 'special_service')),
  applicable_booking_types TEXT NOT NULL,
  is_service_day INTEGER NOT NULL DEFAULT 0 CHECK (is_service_day IN (0, 1)),
  active INTEGER NOT NULL DEFAULT 1 CHECK (active IN (0, 1)),
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (user_id, id),
  UNIQUE (user_id, holiday_date, holiday_type),
  FOREIGN KEY (user_id) REFERENCES auth_users(id)
);
CREATE INDEX IF NOT EXISTS idx_cloud_billing_holidays_date
  ON cloud_billing_holidays(user_id, holiday_date, active);
