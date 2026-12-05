-- Coupons are not part of the Dojo Walk billing workflow.
-- Discount rules are configured by the Admin in Pricing settings and applied
-- automatically by the Worker. Keep historical bill snapshots untouched.
DROP TRIGGER IF EXISTS trg_coupon_redemptions_enforce_limits;
DROP TRIGGER IF EXISTS trg_coupon_redemptions_no_update;
DROP TRIGGER IF EXISTS trg_coupon_redemptions_no_delete;
DROP TABLE IF EXISTS cloud_coupon_redemptions;
DROP TABLE IF EXISTS cloud_coupons;
