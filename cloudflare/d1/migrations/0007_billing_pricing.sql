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
