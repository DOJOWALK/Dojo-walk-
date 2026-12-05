-- Enforce coupon validity and usage limits inside the bill transaction.
-- Enforce coupon validity and redemption limits at insert time.
-- This runs inside the same D1 batch as bill/payment creation, so a rejected
-- redemption aborts the complete onboarding/billing transaction.
CREATE TRIGGER IF NOT EXISTS trg_coupon_redemptions_enforce_limits
BEFORE INSERT ON cloud_coupon_redemptions
BEGIN
  SELECT CASE WHEN NOT EXISTS (
    SELECT 1 FROM cloud_coupons c
    WHERE c.user_id=NEW.user_id
      AND c.code=NEW.coupon_code
      AND c.status IN ('active','scheduled')
      AND c.starts_at<=NEW.redeemed_at
      AND (c.expires_at IS NULL OR c.expires_at>=NEW.redeemed_at)
  ) THEN RAISE(ABORT, 'Coupon is no longer active') END;

  SELECT CASE WHEN (
    SELECT c.usage_limit FROM cloud_coupons c
    WHERE c.user_id=NEW.user_id AND c.code=NEW.coupon_code
  ) IS NOT NULL AND (
    SELECT COUNT(*) FROM cloud_coupon_redemptions r
    WHERE r.user_id=NEW.user_id AND r.coupon_code=NEW.coupon_code
  ) >= (
    SELECT c.usage_limit FROM cloud_coupons c
    WHERE c.user_id=NEW.user_id AND c.code=NEW.coupon_code
  ) THEN RAISE(ABORT, 'Coupon usage limit reached') END;

  SELECT CASE WHEN (
    SELECT c.per_customer_limit FROM cloud_coupons c
    WHERE c.user_id=NEW.user_id AND c.code=NEW.coupon_code
  ) IS NOT NULL AND (
    SELECT COUNT(*) FROM cloud_coupon_redemptions r
    WHERE r.user_id=NEW.user_id
      AND r.coupon_code=NEW.coupon_code
      AND r.customer_id=NEW.customer_id
  ) >= (
    SELECT c.per_customer_limit FROM cloud_coupons c
    WHERE c.user_id=NEW.user_id AND c.code=NEW.coupon_code
  ) THEN RAISE(ABORT, 'Customer coupon usage limit reached') END;
END;
