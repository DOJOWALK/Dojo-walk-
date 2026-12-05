const BILLING_STATUSES = new Set(["draft","generated","pending","partially_paid","paid","overdue","cancelled","refunded"]);
const PAYMENT_STATUSES = new Set(["unpaid","partially_paid","paid","overpaid_review","partially_refunded","refunded"]);
const PRICING_SCOPES = new Set(["monthly","temporary","standard_rate","sunday_addon"]);
const SAFE_AMOUNT = Number.MAX_SAFE_INTEGER;
function record(value,label){if(!value||typeof value!=="object"||Array.isArray(value))throw new Error(`Invalid ${label}`);return value;}
function string(value,label,max=200){if(typeof value!=="string"||!value.trim()||value.length>max)throw new Error(`Invalid ${label}`);return value.trim();}
function amount(value,label,{allowZero=true}={}){if(!Number.isSafeInteger(value)||value<(allowZero?0:1)||value>SAFE_AMOUNT)throw new Error(`Invalid ${label}`);return value;}
function isoDate(value,label,optional=false){if(optional&&(value===null||value===undefined||value===""))return null;if(typeof value!=="string"||Number.isNaN(Date.parse(value)))throw new Error(`Invalid ${label}`);return new Date(value).toISOString();}

export function validatePricingVersion(value){
 const item=record(value,"pricing version"),id=string(item.id,"pricing version id"),scope=string(item.pricingScope,"pricing scope");
 if(!PRICING_SCOPES.has(scope))throw new Error("Unsupported pricing scope");
 const versionNumber=amount(item.versionNumber,"pricing version number",{allowZero:false}),status=string(item.status,"pricing version status");
 if(!["draft","scheduled","published","inactive"].includes(status))throw new Error("Unsupported pricing version status");
 const effectiveAt=isoDate(item.effectiveAt,"pricing effective date"),appliesTo=record(item.appliesTo,"pricing applicability"),payload=record(item.payload,"pricing payload");
 return {id,scope,versionNumber,status,effectiveAt,appliesTo,payload};
}

export function validateBillRecord(value){
 const item=record(value,"bill"),id=string(item.id,"bill id"),customerId=string(item.customerId,"bill customer id"),invoiceNumber=string(item.invoiceNumber,"invoice number",80);
 const periodStart=isoDate(item.billingPeriodStart,"billing period start"),periodEnd=isoDate(item.billingPeriodEnd,"billing period end");
 if(Date.parse(periodEnd)<Date.parse(periodStart))throw new Error("Invalid billing period");
 const invoiceDate=isoDate(item.invoiceDate,"invoice date"),dueDate=isoDate(item.dueDate,"bill due date",true);
 const billingStatus=string(item.billingStatus,"billing status"),paymentStatus=string(item.paymentStatus,"payment status");
 if(!BILLING_STATUSES.has(billingStatus))throw new Error("Unsupported billing status");
 if(!PAYMENT_STATUSES.has(paymentStatus))throw new Error("Unsupported payment status");
 const original=amount(item.originalAmount,"original bill amount"),addon=amount(item.sundayAddonAmount??0,"Sunday add-on amount"),discount=amount(item.discountAmount??0,"bill discount");
 const finalAmount=amount(item.finalAmount,"final bill amount"),received=amount(item.receivedAmount??0,"received amount"),outstanding=amount(item.outstandingAmount??0,"outstanding amount");
 const refunded=amount(item.refundedAmount??0,"refunded amount");
 const adjustmentDelta=item.adjustmentDelta??0;
 if(!Number.isSafeInteger(adjustmentDelta))throw new Error("Invalid adjustment delta");
 if(discount>original+addon||finalAmount!==original+addon-discount)throw new Error("Bill totals do not reconcile");
 const expectedOutstanding=refunded>=finalAmount&&finalAmount>0?0:Math.max(0,finalAmount-received+refunded-adjustmentDelta);
 if(outstanding!==expectedOutstanding)throw new Error("Bill outstanding amount does not reconcile");
 const pricingVersionId=string(item.pricingVersionId,"bill pricing version id"),payload=record(item.payload,"bill snapshot");
 return {id,customerId,invoiceNumber,periodStart,periodEnd,invoiceDate,dueDate,billingStatus,paymentStatus,original,addon,discount,finalAmount,received,outstanding,pricingVersionId,payload};
}

export function validateBillingPayment(value){
 const item=record(value,"billing payment"),id=string(item.id,"billing payment id"),billId=string(item.billId,"payment bill id"),customerId=string(item.customerId,"payment customer id");
 const paidAmount=amount(item.amount,"payment amount",{allowZero:false}),method=string(item.paymentMethod,"payment method");
 if(!["cash","upi","cash_upi","other"].includes(method))throw new Error("Unsupported billing payment method");
 const cash=amount(item.cashAmount??0,"cash payment amount"),upi=amount(item.upiAmount??0,"UPI payment amount");
 if(method==="cash"&&(cash!==paidAmount||upi!==0))throw new Error("Cash payment split does not reconcile");
 if(method==="upi"&&(upi!==paidAmount||cash!==0))throw new Error("UPI payment split does not reconcile");
 if(method==="cash_upi"&&cash+upi!==paidAmount)throw new Error("Cash and UPI split does not reconcile");
 if(method==="other"&&(cash!==0||upi!==0))throw new Error("Other payment cannot contain cash or UPI amounts");
 const paidAt=isoDate(item.paidAt,"payment date"),idempotencyKey=string(item.idempotencyKey,"payment idempotency key",160),payload=record(item.payload,"payment snapshot");
 return {id,billId,customerId,paidAmount,method,cash,upi,paidAt,idempotencyKey,payload};
}

export function validateBillingAdjustment(value){
 const item=record(value,"billing adjustment"),id=string(item.id,"adjustment id"),billId=string(item.billId,"adjustment bill id"),type=string(item.adjustmentType,"adjustment type");
 if(!["credit","debit","refund","reversal"].includes(type))throw new Error("Unsupported billing adjustment type");
 const adjustmentAmount=amount(item.amount,"adjustment amount",{allowZero:false}),reason=string(item.reason,"adjustment reason",1000),idempotencyKey=string(item.idempotencyKey,"adjustment idempotency key",160),payload=record(item.payload,"adjustment snapshot");
 return {id,billId,type,amount:adjustmentAmount,reason,idempotencyKey,payload};
}

export function validateCoupon(value){
 const item=record(value,"coupon"),id=string(item.id,"coupon id"),code=string(item.code,"coupon code",48).toUpperCase(),type=string(item.discountType,"coupon discount type");
 if(!["percentage","fixed"].includes(type))throw new Error("Unsupported coupon discount type");
 const discountValue=amount(item.discountValue,"coupon discount value",{allowZero:false});
 if(type==="percentage"&&discountValue>10000)throw new Error("Coupon percentage exceeds 100%");
 const maximumDiscount=item.maximumDiscount==null?null:amount(item.maximumDiscount,"coupon maximum discount");
 const minimumBill=amount(item.minimumBill??0,"coupon minimum bill"),startsAt=isoDate(item.startsAt,"coupon start date"),expiresAt=isoDate(item.expiresAt,"coupon expiry date",true);
 if(expiresAt&&Date.parse(expiresAt)<Date.parse(startsAt))throw new Error("Coupon expiry precedes start");
 const usageLimit=item.usageLimit==null?null:amount(item.usageLimit,"coupon usage limit",{allowZero:false}),perCustomerLimit=item.perCustomerLimit==null?null:amount(item.perCustomerLimit,"coupon customer limit",{allowZero:false});
 const status=string(item.status,"coupon status");
 if(!["draft","active","inactive","scheduled","expired"].includes(status))throw new Error("Unsupported coupon status");
 const eligibility=record(item.eligibility,"coupon eligibility");
 return {id,code,type,discountValue,maximumDiscount,minimumBill,startsAt,expiresAt,usageLimit,perCustomerLimit,status,eligibility};
}
