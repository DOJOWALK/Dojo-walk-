function requiredString(value, field, max = 200) {
  if (typeof value !== "string" || value.trim().length === 0 || value.length > max) {
    throw new Error(`Invalid ${field}`);
  }
  return value.trim();
}

/**
 * Validate newly received finance records before they are written to D1.
 * Keep these rules aligned with BillingEngine.validateFinanceEntry.
 */
export function validateFinanceRecord(value, kind) {
  const id = requiredString(value.id, `${kind} id`);
  if (typeof value.title !== "string" || value.title.trim().length === 0) {
    throw new Error(`Invalid ${kind} title`);
  }
  if (!Number.isSafeInteger(value.amount) || value.amount <= 0) {
    throw new Error(`Invalid ${kind} amount`);
  }
  if (kind === "payment") {
    const paymentMethod = value.paymentMethod ?? "cash";
    const paymentStatus = value.paymentStatus ?? "advance";
    if (!["cash", "upi"].includes(paymentMethod)) {
      throw new Error("Unsupported payment method");
    }
    if (!["advance", "paid"].includes(paymentStatus)) {
      throw new Error("Unsupported payment status");
    }
  }
  return id;
}
