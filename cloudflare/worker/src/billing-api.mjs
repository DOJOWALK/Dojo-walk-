import {
  validatePricingVersion,
  validateBillRecord,
  validateBillingPayment,
  validateBillingAdjustment,
} from "./billing-validation.mjs";

const json = (value, status = 200) => new Response(JSON.stringify(value), {
  status, headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" },
});
const nowIso = () => new Date().toISOString();
function todayInDojo(){
  const parts=new Intl.DateTimeFormat("en-GB",{timeZone:"Asia/Kolkata",year:"numeric",month:"2-digit",day:"2-digit"}).formatToParts(new Date());
  const values=Object.fromEntries(parts.filter(part=>part.type!=="literal").map(part=>[part.type,part.value]));
  return `${values.year}-${values.month}-${values.day}`;
}
const required = (value, label, max = 200) => {
  if (typeof value !== "string" || !value.trim() || value.length > max) throw new Error(`Invalid ${label}`);
  return value.trim();
};
const safeId = (prefix) => `${prefix}_${crypto.randomUUID().replaceAll("-", "")}`;
const object = (value, label) => {
  if (!value || typeof value !== "object" || Array.isArray(value)) throw new Error(`Invalid ${label}`);
  return value;
};
const integer = (value, label, min = 0) => {
  if (!Number.isSafeInteger(value) || value < min) throw new Error(`Invalid ${label}`);
  return value;
};
async function bodyJson(request) {
  const raw = await request.text();
  if (new TextEncoder().encode(raw).byteLength > 128 * 1024) throw new Error("Payload too large");
  return object(JSON.parse(raw), "request body");
}
async function audit(env, userId, entityType, entityId, action, before, after, reason = null) {
  await env.DB.prepare(
    "INSERT INTO cloud_admin_audit_events (user_id,id,entity_type,entity_id,action,reason,before_payload,after_payload,occurred_at) VALUES (?,?,?,?,?,?,?,?,?)"
  ).bind(userId,safeId("audit"),entityType,entityId,action,reason,
    before == null ? null : JSON.stringify(before),after == null ? null : JSON.stringify(after),nowIso()).run();
}
function valueOrNull(value) {
  if (value == null) return null;
  if (typeof value !== "string" || value.length > 160) throw new Error("Invalid payment reference");
  return value.trim() || null;
}
export function isFullyRefunded(finalAmount, receivedAmount, refundedAmount) {
  return finalAmount > 0 && refundedAmount >= Math.max(finalAmount, receivedAmount);
}
function paymentStatus(finalAmount, receivedAmount, refundedAmount = 0) {
  if (isFullyRefunded(finalAmount, receivedAmount, refundedAmount)) return "refunded";
  if (refundedAmount > 0) return "partially_refunded";
  if (receivedAmount > finalAmount) return "overpaid_review";
  if (receivedAmount === 0) return "unpaid";
  if (receivedAmount < finalAmount) return "partially_paid";
  return "paid";
}
function validatePricingPayload(scope, payload) {
  object(payload,"pricing payload");
  if(scope==="monthly"||scope==="temporary"){
    if(!Array.isArray(payload.plans)||payload.plans.length<1||payload.plans.length>20)throw new Error("Pricing version must contain plans");
    const ids=new Set();
    for(const plan of payload.plans){
      object(plan,"plan");
      const id=required(plan.id,"plan id");
      if(ids.has(id))throw new Error("Duplicate plan id");
      ids.add(id);
      integer(plan.price,"plan price");
      const walks=integer(plan.walksPerDay,"walks per day",1);
      if(walks>4)throw new Error("Walks per day cannot exceed four");
      integer(plan.walkDurationMinutes,"walk duration",1);
    }
  }else if(scope==="standard_rate"){
    integer(payload.perWalkRate,"standard per-walk rate");
    integer(payload.walkDurationMinutes,"standard walk duration",1);
  }else if(scope==="sunday_addon"){
    if(typeof payload.enabled!=="boolean")throw new Error("Sunday add-on enabled flag is required");
    if(payload.enabled){
      if(!["per_sunday","fixed_monthly"].includes(payload.pricingMethod))throw new Error("Invalid Sunday add-on pricing method");
      if(payload.pricingMethod==="per_sunday")integer(payload.perSundayPrice,"per-Sunday price");
      else integer(payload.fixedMonthlyPrice,"fixed monthly price");
      if(!Array.isArray(payload.eligiblePlans)||payload.eligiblePlans.length===0)throw new Error("Sunday add-on eligible plans are required");
    }
  }
  return payload;
}
function countSundays(start,end){
  let count=0;
  for(let day=new Date(Date.UTC(start.getUTCFullYear(),start.getUTCMonth(),start.getUTCDate()));day<=end;day.setUTCDate(day.getUTCDate()+1)){
    if(day.getUTCDay()===0)count++;
  }
  return count;
}
export function compareDiscountPriority(left,right){
  const payload = row => {
    if (typeof row.payload === "string") {
      try { return JSON.parse(row.payload); } catch { return {}; }
    }
    return row.payload && typeof row.payload === "object" ? row.payload : {};
  };
  const a=payload(left),b=payload(right);
  const planSpecificity = config => Array.isArray(config.planIds)&&config.planIds.length>0 ? 1 : 0;
  const bookingSpecificity = config => Array.isArray(config.bookingTypes)&&config.bookingTypes.length>0 ? 1 : 0;
  const planOrder=planSpecificity(b)-planSpecificity(a);
  if(planOrder!==0)return planOrder;
  const bookingOrder=bookingSpecificity(b)-bookingSpecificity(a);
  if(bookingOrder!==0)return bookingOrder;
  const effectiveOrder=String(right.effective_at??"").localeCompare(String(left.effective_at??""));
  if(effectiveOrder!==0)return effectiveOrder;
  const createdOrder=String(right.created_at??"").localeCompare(String(left.created_at??""));
  if(createdOrder!==0)return createdOrder;
  return String(left.id??"").localeCompare(String(right.id??""));
}
function discountValue(base, config){
  const value=integer(config.discountValue,"discount value",1);
  let result=config.discountType==="percentage"
    ? Number((BigInt(base)*BigInt(value)+5000n)/10000n)
    : config.discountType==="fixed" ? value : 0;
  if(config.discountType!=="percentage"&&config.discountType!=="fixed")throw new Error("Unsupported discount type");
  if(config.maximumDiscount!=null)result=Math.min(result,integer(config.maximumDiscount,"maximum discount"));
  return Math.min(base,result);
}
async function resolveDiscount(env,userId,_body,customerId,planId,bookingType,base,asOf=nowIso()){
  const rows=await env.DB.prepare(
    "SELECT id,status,effective_at,expires_at,payload,created_at FROM cloud_discount_configs WHERE user_id=? AND status IN ('active','scheduled') AND effective_at<=? AND (expires_at IS NULL OR expires_at>=?) ORDER BY effective_at DESC,created_at DESC"
  ).bind(userId,asOf,asOf).all();
  const prioritized=[...(rows.results??[])].sort(compareDiscountPriority);
  for(const row of prioritized){
    const config=JSON.parse(row.payload);
    if(Array.isArray(config.bookingTypes)&&!config.bookingTypes.includes(bookingType))continue;
    if(Array.isArray(config.planIds)&&!config.planIds.includes(planId))continue;
    if(config.minimumBill!=null&&base<integer(config.minimumBill,"minimum bill"))continue;
    if(config.firstTimeOnly===true){
      const priorBills=await env.DB.prepare("SELECT COUNT(*) AS count FROM cloud_bills WHERE user_id=? AND customer_id=? AND billing_status!='cancelled'").bind(userId,customerId).first();
      if((priorBills?.count??0)>0)continue;
    }
    return {amount:discountValue(base,config),configId:row.id};
  }
  return {amount:0,configId:null};
}
async function latestPricing(env, userId, scope, asOf=nowIso()) {
  return env.DB.prepare(
    "SELECT id,version_number,pricing_scope,status,effective_at,applies_to,payload FROM cloud_pricing_versions WHERE user_id=? AND pricing_scope=? AND status IN ('published','scheduled') AND effective_at<=? ORDER BY effective_at DESC,version_number DESC LIMIT 1"
  ).bind(userId,scope,asOf).first();
}
async function handlePricing(request, env, userId, url) {
  if (request.method === "GET" && url.pathname === "/v1/pricing") {
    const scope = url.searchParams.get("scope");
    const rows = scope
      ? await env.DB.prepare("SELECT id,version_number,pricing_scope,status,effective_at,applies_to,payload,created_at,published_at FROM cloud_pricing_versions WHERE user_id=? AND pricing_scope=? ORDER BY version_number DESC LIMIT 100").bind(userId,scope).all()
      : await env.DB.prepare("SELECT id,version_number,pricing_scope,status,effective_at,applies_to,payload,created_at,published_at FROM cloud_pricing_versions WHERE user_id=? ORDER BY pricing_scope,version_number DESC LIMIT 200").bind(userId).all();
    return json({ok:true,versions:(rows.results??[]).map(row=>({...row,appliesTo:JSON.parse(row.applies_to),payload:JSON.parse(row.payload)}))});
  }
  if (request.method === "POST" && url.pathname === "/v1/pricing/drafts") {
    const body = await bodyJson(request);
    const item = validatePricingVersion({
      id: body.id ?? safeId("price"), pricingScope: body.pricingScope,
      versionNumber: body.versionNumber, status: "draft",
      effectiveAt: body.effectiveAt, appliesTo: body.appliesTo, payload: body.payload,
    });
    validatePricingPayload(item.scope,item.payload);
    const duplicate = await env.DB.prepare("SELECT 1 FROM cloud_pricing_versions WHERE user_id=? AND pricing_scope=? AND version_number=?")
      .bind(userId,item.scope,item.versionNumber).first();
    if (duplicate) return json({error:"Pricing version number already exists"},409);
    const created = nowIso();
    await env.DB.prepare(
      "INSERT INTO cloud_pricing_versions (user_id,id,version_number,pricing_scope,status,effective_at,applies_to,payload,created_at,published_at) VALUES (?,?,?,?,?,?,?,?,?,NULL)"
    ).bind(userId,item.id,item.versionNumber,item.scope,"draft",item.effectiveAt,JSON.stringify(item.appliesTo),JSON.stringify(item.payload),created).run();
    await audit(env,userId,"pricing_version",item.id,"draft_created",null,item);
    return json({ok:true,id:item.id,status:"draft"},201);
  }
  const publishMatch = /^\/v1\/pricing\/([^/]+)\/publish$/.exec(url.pathname);
  if (request.method === "POST" && publishMatch) {
    const id = decodeURIComponent(publishMatch[1]);
    const draft = await env.DB.prepare("SELECT * FROM cloud_pricing_versions WHERE user_id=? AND id=?").bind(userId,id).first();
    if (!draft) return json({error:"Pricing draft not found"},404);
    if (draft.status !== "draft" && draft.status !== "scheduled") return json({error:"Only draft or scheduled pricing can be published"},409);
    const body = await bodyJson(request);
    const effectiveAt = body.effectiveAt ? new Date(body.effectiveAt).toISOString() : draft.effective_at;
    if (Number.isNaN(Date.parse(effectiveAt))) return json({error:"Invalid effective date"},400);
    const payload = JSON.parse(draft.payload);
    const appliesTo = JSON.parse(draft.applies_to);
    validatePricingPayload(draft.pricing_scope,payload);
    const published = nowIso();
    const nextStatus = Date.parse(effectiveAt) > Date.now() ? "scheduled" : "published";
    const statements = [
      env.DB.prepare("UPDATE cloud_pricing_versions SET status=?,effective_at=?,published_at=? WHERE user_id=? AND id=? AND status IN ('draft','scheduled')")
        .bind(nextStatus,effectiveAt,published,userId,id),
      env.DB.prepare("INSERT INTO cloud_admin_audit_events (user_id,id,entity_type,entity_id,action,reason,before_payload,after_payload,occurred_at) VALUES (?,?,?,?,?,?,?,?,?)")
        .bind(userId,safeId("audit"),"pricing_version",id,"pricing_"+nextStatus,body.reason??null,JSON.stringify({status:draft.status,effectiveAt:draft.effective_at}),JSON.stringify({status:nextStatus,effectiveAt,payload,appliesTo}),published),
    ];
    await env.DB.batch(statements);
    return json({ok:true,id,status:nextStatus,effectiveAt});
  }
  return null;
}
function dateOnly(value,label){
  if(typeof value!=="string"||!/^\d{4}-\d{2}-\d{2}$/.test(value))throw new Error(`Invalid ${label}`);
  const date=new Date(value+"T00:00:00.000Z");
  if(Number.isNaN(date.getTime())||date.toISOString().slice(0,10)!==value)throw new Error(`Invalid ${label}`);
  return date;
}
export function anchoredCycleDate(anchorDay,year,monthIndex){
  const lastDay=new Date(Date.UTC(year,monthIndex+1,0)).getUTCDate();
  return new Date(Date.UTC(year,monthIndex,Math.min(anchorDay,lastDay)));
}
export function nextAnchoredDate(joiningDate,afterDate,anchor=joiningDate.getUTCDate()){
  let year=afterDate.getUTCFullYear(),month=afterDate.getUTCMonth();
  const make=(y,m)=>{
    const last=new Date(Date.UTC(y,m+1,0)).getUTCDate();
    return new Date(Date.UTC(y,m,Math.min(anchor,last)));
  };
  let candidate=make(year,month);
  if(candidate<=afterDate){month++;if(month>11){month=0;year++;}candidate=make(year,month);}
  return candidate<joiningDate?joiningDate:candidate;
}
async function handleBillingProfiles(request,env,userId,url){
  if(request.method==="GET"&&url.pathname==="/v1/billing/profiles"){
    const customerId=url.searchParams.get("customerId");
    const rows=customerId
      ? await env.DB.prepare("SELECT * FROM cloud_billing_profiles WHERE user_id=? AND customer_id=? ORDER BY created_at DESC").bind(userId,customerId).all()
      : await env.DB.prepare("SELECT * FROM cloud_billing_profiles WHERE user_id=? ORDER BY next_billing_date LIMIT 500").bind(userId).all();
    return json({ok:true,profiles:(rows.results??[]).map(row=>({id:row.id,customerId:row.customer_id,bookingId:row.booking_id,joiningDate:row.joining_date,anchorDay:row.anchor_day,billingCycle:row.billing_cycle,nextBillingDate:row.next_billing_date,dueArrangement:row.due_arrangement,dueDate:row.due_date,sundayAddonEnabled:row.sunday_addon_enabled===1,sundayAddonSnapshot:JSON.parse(row.sunday_addon_snapshot),status:row.status,details:JSON.parse(row.payload)}))});
  }
  if(request.method==="POST"&&url.pathname==="/v1/billing/profiles"){
    const body=await bodyJson(request);
    const id=required(body.id??safeId("billing_profile"),"billing profile id");
    const customerId=required(body.customerId,"customer id"),bookingId=required(body.bookingId,"booking id");
    const [customerRow,bookingRow]=await Promise.all([
      env.DB.prepare("SELECT id FROM cloud_customers WHERE user_id=? AND id=?").bind(userId,customerId).first(),
      env.DB.prepare("SELECT id FROM cloud_bookings WHERE user_id=? AND id=? AND customer_id=?").bind(userId,bookingId,customerId).first(),
    ]);
    if(!customerRow||!bookingRow)return json({error:"Customer or booking not found in this owner account"},404);
    const joiningDate=dateOnly(body.joiningDate,"joining date"),cycle=required(body.billingCycle,"billing cycle");
    if(!["monthly","one_time"].includes(cycle))return json({error:"Invalid billing cycle"},400);
    const anchorDay=integer(body.anchorDay??joiningDate.getUTCDate(),"billing anchor day",1);
    if(anchorDay>31)return json({error:"Invalid billing anchor day"},400);
    const localParts=new Intl.DateTimeFormat("en-GB",{timeZone:"Asia/Kolkata",year:"numeric",month:"2-digit",day:"2-digit"}).formatToParts(new Date());
    const localValues=Object.fromEntries(localParts.filter(part=>part.type!=="literal").map(part=>[part.type,part.value]));
    const today=dateOnly(`${localValues.year}-${localValues.month}-${localValues.day}`,"current local date");
    const nextDate=cycle==="monthly"
      ? (body.nextBillingDate?dateOnly(body.nextBillingDate,"next billing date"):nextAnchoredDate(joiningDate,today,anchorDay))
      : null;
    const dueDate=body.dueDate?dateOnly(body.dueDate,"payment due date"):null;
    const dueArrangement=required(body.dueArrangement??"custom","due arrangement",60);
    const addon=body.sundayAddonEnabled===true?1:0;
    const addonSnapshot=object(body.sundayAddonSnapshot??{},"Sunday Add-on snapshot");
    const status=required(body.status??"active","billing profile status");
    if(!["active","paused","closed"].includes(status))return json({error:"Invalid billing profile status"},400);
    let details=object(body.details??{},"billing profile details");
    const created=nowIso();
    const prior=await env.DB.prepare("SELECT * FROM cloud_billing_profiles WHERE user_id=? AND booking_id=?").bind(userId,bookingId).first();
    if(prior&&(prior.joining_date!==joiningDate.toISOString().slice(0,10)||prior.anchor_day!==anchorDay||prior.billing_cycle!==cycle)){
      return json({error:"A billing profile's original joining date, anchor day and billing cycle cannot be changed"},409);
    }
    if(prior&&body.details==null){
      try{details=JSON.parse(prior.payload);}catch{return json({error:"Billing profile details are invalid"},409);}
    }
    const sql="INSERT INTO cloud_billing_profiles (user_id,id,customer_id,booking_id,joining_date,anchor_day,billing_cycle,next_billing_date,due_arrangement,due_date,sunday_addon_enabled,sunday_addon_snapshot,status,payload,created_at,updated_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?) ON CONFLICT(user_id,booking_id) DO UPDATE SET customer_id=excluded.customer_id,joining_date=excluded.joining_date,anchor_day=excluded.anchor_day,billing_cycle=excluded.billing_cycle,next_billing_date=excluded.next_billing_date,due_arrangement=excluded.due_arrangement,due_date=excluded.due_date,sunday_addon_enabled=excluded.sunday_addon_enabled,sunday_addon_snapshot=excluded.sunday_addon_snapshot,status=excluded.status,payload=excluded.payload,updated_at=excluded.updated_at";
    await env.DB.batch([
      env.DB.prepare(sql).bind(userId,id,customerId,bookingId,joiningDate.toISOString().slice(0,10),anchorDay,cycle,nextDate?.toISOString().slice(0,10)??null,dueArrangement,dueDate?.toISOString().slice(0,10)??null,addon,JSON.stringify(addonSnapshot),status,JSON.stringify(details),prior?.created_at??created,created),
      env.DB.prepare("INSERT INTO cloud_admin_audit_events (user_id,id,entity_type,entity_id,action,reason,before_payload,after_payload,occurred_at) VALUES (?,?,?,?,?,?,?,?,?)")
        .bind(userId,safeId("audit"),"billing_profile",prior?.id??id,prior?"billing_profile_updated":"billing_profile_created",body.reason??null,prior?JSON.stringify(prior):null,JSON.stringify({customerId,bookingId,joiningDate:body.joiningDate,anchorDay,cycle,nextBillingDate:nextDate?.toISOString().slice(0,10)??null,dueArrangement,dueDate:dueDate?.toISOString().slice(0,10)??null,addon,addonSnapshot,status,details}),created),
    ]);
    return json({ok:true,id:prior?.id??id,bookingId,nextBillingDate:nextDate?.toISOString().slice(0,10)??null,status},prior?200:201);
  }
  return null;
}
async function handleBillingSummary(request,env,userId,url){
  if(request.method!=="GET"||url.pathname!=="/v1/billing/summary")return null;
  await env.DB.prepare("UPDATE cloud_bills SET billing_status='overdue',updated_at=? WHERE user_id=? AND billing_status IN ('generated','pending','partially_paid') AND outstanding_amount_rupees>0 AND due_date IS NOT NULL AND due_date<?")
    .bind(nowIso(),userId,todayInDojo()).run();
  const [bills,payments]=await Promise.all([
    env.DB.prepare("SELECT COUNT(*) AS bill_count,COALESCE(SUM(final_amount_rupees),0) AS billed,COALESCE(SUM(received_amount_rupees-refunded_amount_rupees),0) AS received,COALESCE(SUM(refunded_amount_rupees),0) AS refunded,COALESCE(SUM(outstanding_amount_rupees),0) AS outstanding,COALESCE(SUM(CASE WHEN billing_status='overdue' THEN outstanding_amount_rupees ELSE 0 END),0) AS overdue,COALESCE(SUM(CASE WHEN payment_status='unpaid' THEN 1 ELSE 0 END),0) AS unpaid_count,COALESCE(SUM(CASE WHEN payment_status='partially_paid' THEN 1 ELSE 0 END),0) AS partial_count FROM cloud_bills WHERE user_id=? AND billing_status!='cancelled'").bind(userId).first(),
    env.DB.prepare("SELECT COALESCE(SUM(amount_rupees),0) AS gross_collected,COALESCE(SUM(cash_amount_rupees),0) AS cash,COALESCE(SUM(upi_amount_rupees),0) AS upi,COALESCE(SUM(CASE WHEN payment_method='other' THEN amount_rupees ELSE 0 END),0) AS other FROM cloud_billing_payments WHERE user_id=?").bind(userId).first(),
  ]);
  return json({ok:true,summary:{billCount:bills.bill_count,billedAmount:bills.billed,grossCollectedAmount:payments.gross_collected,receivedAmount:bills.received,netReceivedAmount:bills.received,refundedAmount:bills.refunded,outstandingAmount:bills.outstanding,overdueAmount:bills.overdue,unpaidBills:bills.unpaid_count,partiallyPaidBills:bills.partial_count,cashReceived:payments.cash,upiReceived:payments.upi,otherReceived:payments.other}});
}
async function pricingAppliesToBooking(env,userId,version,customerId,bookingId,periodStart,candidateCustomer=null){
  const applies=JSON.parse(version.applies_to??"{}");
  const mode=applies.customers??"future_date";
  const effective=new Date(version.effective_at);
  if(mode==="future_date")return periodStart>=effective;
  if(mode==="selected_customers"){
    return Array.isArray(applies.customerIds)&&applies.customerIds.includes(customerId)&&periodStart>=effective;
  }
  if(mode==="new_only"){
    let payload=candidateCustomer;
    if(!payload){
      const customer=await env.DB.prepare("SELECT payload FROM cloud_customers WHERE user_id=? AND id=?").bind(userId,customerId).first();
      if(!customer)return false;
      try{payload=JSON.parse(customer.payload);}catch{return false;}
    }
    const createdAt=Date.parse(payload.createdAt??"");
    return Number.isFinite(createdAt)&&createdAt>=effective.getTime();
  }
  if(mode==="next_renewal"){
    if(!bookingId||candidateCustomer)return false;
    const profile=await env.DB.prepare("SELECT next_billing_date FROM cloud_billing_profiles WHERE user_id=? AND booking_id=? AND status='active'").bind(userId,bookingId).first();
    if(!profile?.next_billing_date)return false;
    const renewal=new Date(profile.next_billing_date+"T00:00:00.000Z");
    return periodStart>=effective&&renewal>=effective;
  }
  return false;
}
export function onboardingBookingMatchesPlan(booking, bookingType, plan) {
  if(!booking||typeof booking!=="object"||!plan||typeof plan!=="object")return false;
  if(!["monthly","temporary"].includes(bookingType))return false;
  const bookingPlan=String(booking.billingPlan??"");
  const duration=Number(booking.durationMinutes);
  const customTimes=Array.isArray(booking.customTimes)?booking.customTimes:[];
  const configuredWalks=customTimes.length||(booking.walkSession==="both"?2:1);
  return !(
    (bookingType==="temporary"&&bookingPlan!=="temporary")||
    (bookingType==="monthly"&&bookingPlan==="temporary")||
    duration!==Number(plan.walkDurationMinutes)||
    configuredWalks!==Number(plan.walksPerDay)
  );
}

function stableJsonValue(value) {
  if (Array.isArray(value)) return value.map(stableJsonValue);
  if (value && typeof value === "object") return Object.fromEntries(Object.keys(value).sort().map(key => [key, stableJsonValue(value[key])]));
  return value;
}
function sameJsonValue(left, right) {
  const parse = value => {
    if (typeof value !== "string") return value;
    try { return JSON.parse(value); } catch { return value; }
  };
  return JSON.stringify(stableJsonValue(parse(left ?? {}))) === JSON.stringify(stableJsonValue(parse(right ?? {})));
}
export function billReplayMatches(replay, request) {
  let snapshot;
  try { snapshot = typeof replay.payload === "string" ? JSON.parse(replay.payload) : replay.payload; }
  catch { return false; }
  return replay.customer_id === request.customerId &&
    replay.booking_id === request.bookingId &&
    replay.pricing_version_id === request.pricingVersionId &&
    replay.billing_period_start === String(request.billingPeriodStart ?? "").slice(0, 10) &&
    replay.billing_period_end === String(request.billingPeriodEnd ?? "").slice(0, 10) &&
    snapshot?.bookingType === request.bookingType &&
    snapshot?.planId === request.planId &&
    ((snapshot?.sundayAddonSelected === true) ||
      (snapshot?.sundayAddonSelected == null && (snapshot?.sundayAddonVersionId != null || Number(snapshot?.sundayAddonAmount ?? 0) > 0))) === (request.sundayAddonSelected === true) &&
    (request.sundayAddonVersionId === undefined || (snapshot?.sundayAddonVersionId ?? null) === (request.sundayAddonVersionId ?? null)) &&
    (request.expectedFinalAmount === undefined || snapshot?.finalAmount === request.expectedFinalAmount);
}
export function paymentReplayMatches(existing, request) {
  let payload;
  try { payload = typeof existing.payload === "string" ? JSON.parse(existing.payload) : existing.payload; }
  catch { return false; }
  return existing.id === request.id && existing.bill_id === request.billId &&
    existing.customer_id === request.customerId && existing.amount_rupees === request.paidAmount &&
    existing.payment_method === request.method && existing.cash_amount_rupees === request.cash &&
    existing.upi_amount_rupees === request.upi && (existing.reference ?? null) === (request.reference ?? null) &&
    existing.paid_at === request.paidAt && sameJsonValue(payload, request.payload);
}
export function adjustmentReplayMatches(existing, request) {
  let payload;
  try { payload = typeof existing.payload === "string" ? JSON.parse(existing.payload) : existing.payload; }
  catch { return false; }
  return existing.id === request.id && existing.bill_id === request.billId &&
    existing.adjustment_type === request.type && existing.amount_rupees === request.amount &&
    existing.reason === request.reason && sameJsonValue(payload, request.payload);
}

export function validateAdjustmentAgainstBill(bill,type,amount){
  if(["cancelled","refunded"].includes(bill.billing_status))throw new Error("Cancelled or refunded bills cannot be adjusted");
  if(type==="credit"&&amount>bill.outstanding_amount_rupees)throw new Error("Credit adjustment cannot exceed the bill's outstanding amount");
}
export function adjustmentReversalDelta(originalType,amount){
  if(!["credit","debit"].includes(originalType))throw new Error("Only credit or debit adjustments can be reversed");
  if(!Number.isSafeInteger(amount)||amount<=0)throw new Error("Invalid reversal amount");
  return originalType==="credit"?-amount:amount;
}
export function mergeBillingProfilePayload(existingPayload,billingFields){
  let prior={};
  if(existingPayload!=null){
    try{prior=typeof existingPayload==="string"?JSON.parse(existingPayload):existingPayload;}
    catch{throw new Error("Billing profile details are invalid");}
    if(!prior||typeof prior!=="object"||Array.isArray(prior))throw new Error("Billing profile details are invalid");
  }
  return {...prior,...billingFields};
}
export function buildBillWriteStatements({
  env,userId,body,id,customerId,bookingId,planId,invoiceNumber,idempotencyKey,
  start,end,invoiceDate,dueDate,billingStatus,payment,original,addon,discount,
  finalAmount,receivedAmount,outstandingAmount,versionId,snapshot,created,
  initialPayment,bookingType,monthlyProfile,nextRenewalDate,
  joiningDate,anchorDay,addonVersionId,prefixStatements=[],
}) {
  const statements=[
      ...prefixStatements,
      env.DB.prepare("INSERT INTO cloud_bills (user_id,id,customer_id,booking_id,invoice_number,idempotency_key,billing_period_start,billing_period_end,invoice_date,due_date,billing_status,payment_status,original_amount_rupees,sunday_addon_rupees,discount_rupees,final_amount_rupees,received_amount_rupees,outstanding_amount_rupees,pricing_version_id,payload,created_at,updated_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)")
        .bind(userId,id,customerId,bookingId,invoiceNumber,idempotencyKey,start.toISOString().slice(0,10),end.toISOString().slice(0,10),invoiceDate.toISOString(),dueDate?.toISOString().slice(0,10)??null,billingStatus,payment,original,addon,discount,finalAmount,receivedAmount,outstandingAmount,versionId,JSON.stringify(snapshot),created,created),
      ...(initialPayment?[
        env.DB.prepare("INSERT INTO cloud_billing_payments (user_id,id,bill_id,customer_id,amount_rupees,payment_method,cash_amount_rupees,upi_amount_rupees,reference,paid_at,idempotency_key,payload,created_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)")
          .bind(userId,initialPayment.id,id,customerId,initialPayment.paidAmount,initialPayment.method,initialPayment.cash,initialPayment.upi,valueOrNull(body.initialPayment.reference),initialPayment.paidAt,initialPayment.idempotencyKey,JSON.stringify(initialPayment.payload),created),
        env.DB.prepare("INSERT INTO cloud_admin_audit_events (user_id,id,entity_type,entity_id,action,reason,before_payload,after_payload,occurred_at) VALUES (?,?,?,?,?,?,?,?,?)")
          .bind(userId,safeId("audit"),"bill",id,"initial_payment_recorded",null,JSON.stringify({received:0,outstanding:finalAmount}),JSON.stringify({paymentId:initialPayment.id,amount:initialPayment.paidAmount,method:initialPayment.method}),created),
      ]:[]),
      env.DB.prepare("INSERT INTO cloud_admin_audit_events (user_id,id,entity_type,entity_id,action,reason,before_payload,after_payload,occurred_at) VALUES (?,?,?,?,?,?,?,?,?)")
        .bind(userId,safeId("audit"),"bill",id,"bill_generated",null,null,JSON.stringify(snapshot),created),
    ];
    if(bookingType==="monthly"&&bookingId){
      const profileId=monthlyProfile?.id??safeId("billing_profile");
      const profilePayload=mergeBillingProfilePayload(monthlyProfile?.payload,{
        pricingVersionId:versionId,planId,sundayAddonSelected:body.sundayAddonSelected===true,
      });
      const addonSnapshot={versionId:addonVersionId,amount:addon,selected:body.sundayAddonSelected===true};
      if(monthlyProfile){
        statements.push(env.DB.prepare("UPDATE cloud_billing_profiles SET next_billing_date=?,due_date=?,sunday_addon_enabled=?,sunday_addon_snapshot=?,payload=?,updated_at=? WHERE user_id=? AND booking_id=?")
          .bind(nextRenewalDate.toISOString().slice(0,10),dueDate?.toISOString().slice(0,10)??monthlyProfile.due_date,body.sundayAddonSelected===true?1:0,JSON.stringify(addonSnapshot),JSON.stringify(profilePayload),created,userId,bookingId));
      }else{
        statements.push(env.DB.prepare("INSERT INTO cloud_billing_profiles (user_id,id,customer_id,booking_id,joining_date,anchor_day,billing_cycle,next_billing_date,due_arrangement,due_date,sunday_addon_enabled,sunday_addon_snapshot,status,payload,created_at,updated_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)")
          .bind(userId,profileId,customerId,bookingId,joiningDate.toISOString().slice(0,10),anchorDay,"monthly",nextRenewalDate.toISOString().slice(0,10),"custom",dueDate?.toISOString().slice(0,10)??null,body.sundayAddonSelected===true?1:0,JSON.stringify(addonSnapshot),"active",JSON.stringify(profilePayload),created,created));
      }
      statements.push(env.DB.prepare("INSERT INTO cloud_admin_audit_events (user_id,id,entity_type,entity_id,action,reason,before_payload,after_payload,occurred_at) VALUES (?,?,?,?,?,?,?,?,?)")
        .bind(userId,safeId("audit"),"billing_profile",profileId,monthlyProfile?"renewal_advanced":"billing_profile_created",null,monthlyProfile?JSON.stringify({nextBillingDate:monthlyProfile.next_billing_date}):null,JSON.stringify({joiningDate:joiningDate.toISOString().slice(0,10),anchorDay,nextBillingDate:nextRenewalDate.toISOString().slice(0,10),sundayAddon:addonSnapshot}),created));
    }

  return statements;
}
export function onboardingPayloadMatches(stored, candidate) {
  const normalize = (value) => {
    if (Array.isArray(value)) return value.map(normalize);
    if (value && typeof value === "object") {
      return Object.fromEntries(
        Object.keys(value)
          .filter((key) => key !== "createdAt" && key !== "updatedAt")
          .sort()
          .map((key) => [key, normalize(value[key])]),
      );
    }
    return value;
  };
  return JSON.stringify(normalize(stored)) === JSON.stringify(normalize(candidate));
}
export function stampOnboardingCustomer(candidate, timestamp) {
  return { ...candidate, createdAt: timestamp, updatedAt: timestamp };
}

async function handleBills(request, env, userId, url) {
  const duePrefix="/v1/billing/bills/";
  if(request.method==="POST"&&url.pathname.startsWith(duePrefix)&&url.pathname.endsWith("/cancel")){
    const id=decodeURIComponent(url.pathname.slice(duePrefix.length,-"/cancel".length));
    if(!id||id.includes("/"))return json({error:"Invalid bill id"},400);
    const body=await bodyJson(request),reason=required(body.reason,"cancellation reason",1000);
    const bill=await env.DB.prepare("SELECT * FROM cloud_bills WHERE user_id=? AND id=?").bind(userId,id).first();
    if(!bill)return json({error:"Bill not found"},404);
    if(["cancelled","refunded"].includes(bill.billing_status))return json({error:"Bill is already cancelled or refunded"},409);
    if(bill.received_amount_rupees>bill.refunded_amount_rupees)return json({error:"Refund received payments before cancelling this bill"},409);
    const updated=nowIso();
    const results=await env.DB.batch([
      env.DB.prepare("UPDATE cloud_bills SET billing_status='cancelled',outstanding_amount_rupees=0,updated_at=? WHERE user_id=? AND id=? AND updated_at=? AND received_amount_rupees=? AND refunded_amount_rupees=? AND billing_status NOT IN ('cancelled','refunded') AND received_amount_rupees<=refunded_amount_rupees")
        .bind(updated,userId,id,bill.updated_at,bill.received_amount_rupees,bill.refunded_amount_rupees),
      env.DB.prepare("INSERT INTO cloud_admin_audit_events (user_id,id,entity_type,entity_id,action,reason,before_payload,after_payload,occurred_at) SELECT ?,?,?,?,?,?,?,?,? WHERE changes()=1 AND EXISTS (SELECT 1 FROM cloud_bills WHERE user_id=? AND id=? AND billing_status='cancelled' AND updated_at=?)")
        .bind(userId,safeId("audit"),"bill",id,"bill_cancelled",reason,JSON.stringify({billingStatus:bill.billing_status,outstanding:bill.outstanding_amount_rupees}),JSON.stringify({billingStatus:"cancelled",outstanding:0}),updated,userId,id,updated),
    ]);
    if((results?.[0]?.meta?.changes??0)!==1)return json({error:"Bill changed while cancelling. Refresh the invoice and retry."},409);
    const cancelled=await env.DB.prepare("SELECT id FROM cloud_bills WHERE user_id=? AND id=? AND billing_status='cancelled' AND updated_at=?").bind(userId,id,updated).first();
    if(!cancelled)return json({error:"Bill changed while cancelling. Refresh the invoice and retry."},409);
    return json({ok:true,id,billingStatus:"cancelled"});
  }
  if(request.method==="POST"&&url.pathname.startsWith(duePrefix)&&url.pathname.endsWith("/due-date")){
    const id=decodeURIComponent(url.pathname.slice(duePrefix.length,-"/due-date".length));
    if(!id||id.includes("/"))return json({error:"Invalid bill id"},400);
    const body=await bodyJson(request);
    let dueDate=null;
    try{dueDate=body.dueDate?dateOnly(body.dueDate,"payment due date"):null;}
    catch(error){return json({error:error instanceof Error?error.message:"Invalid due date"},400);}
    const bill=await env.DB.prepare("SELECT * FROM cloud_bills WHERE user_id=? AND id=?").bind(userId,id).first();
    if(!bill)return json({error:"Bill not found"},404);
    if(["cancelled","refunded"].includes(bill.billing_status))return json({error:"Cannot change due date for cancelled or refunded bills"},409);
    const updated=nowIso();
    await env.DB.batch([
      env.DB.prepare("UPDATE cloud_bills SET due_date=?,updated_at=? WHERE user_id=? AND id=?").bind(dueDate?.toISOString().slice(0,10)??null,updated,userId,id),
      env.DB.prepare("UPDATE cloud_billing_profiles SET due_date=?,updated_at=? WHERE user_id=? AND booking_id=?").bind(dueDate?.toISOString().slice(0,10)??null,updated,userId,bill.booking_id),
      env.DB.prepare("INSERT INTO cloud_admin_audit_events (user_id,id,entity_type,entity_id,action,reason,before_payload,after_payload,occurred_at) VALUES (?,?,?,?,?,?,?,?,?)")
        .bind(userId,safeId("audit"),"bill",id,"due_date_changed",body.reason??null,JSON.stringify({dueDate:bill.due_date}),JSON.stringify({dueDate:dueDate?.toISOString().slice(0,10)??null}),updated),
    ]);
    return json({ok:true,id,dueDate:dueDate?.toISOString().slice(0,10)??null});
  }
  if (request.method === "GET" && url.pathname === "/v1/billing/bills") {
    await env.DB.prepare("UPDATE cloud_bills SET billing_status='overdue',updated_at=? WHERE user_id=? AND billing_status IN ('generated','pending','partially_paid') AND outstanding_amount_rupees>0 AND due_date IS NOT NULL AND due_date<?")
      .bind(nowIso(),userId,todayInDojo()).run();
    const customerId=url.searchParams.get("customerId"),status=url.searchParams.get("billingStatus");
    let query="SELECT b.*,c.payload AS customer_payload FROM cloud_bills b LEFT JOIN cloud_customers c ON c.user_id=b.user_id AND c.id=b.customer_id WHERE b.user_id=?",args=[userId];
    if(customerId){query+=" AND b.customer_id=?";args.push(customerId);}
    if(status){query+=" AND b.billing_status=?";args.push(status);}
    query+=" ORDER BY b.invoice_date DESC LIMIT 250";
    const rows=await env.DB.prepare(query).bind(...args).all();
    return json({ok:true,bills:(rows.results??[]).map(row=>{
      let customer={};try{customer=row.customer_payload?JSON.parse(row.customer_payload):{};}catch{}
      return {
      id:row.id,customerId:row.customer_id,customerName:customer.name??"",customerPhone:customer.phone??"",bookingId:row.booking_id,invoiceNumber:row.invoice_number,
      billingPeriodStart:row.billing_period_start,billingPeriodEnd:row.billing_period_end,
      invoiceDate:row.invoice_date,dueDate:row.due_date,billingStatus:row.billing_status,
      paymentStatus:row.payment_status,originalAmount:row.original_amount_rupees,
      sundayAddonAmount:row.sunday_addon_rupees,discountAmount:row.discount_rupees,
      finalAmount:row.final_amount_rupees,receivedAmount:row.received_amount_rupees,
      outstandingAmount:row.outstanding_amount_rupees,pricingVersionId:row.pricing_version_id,
      snapshot:JSON.parse(row.payload),
    };})});
  }
  if(request.method==="POST"&&url.pathname==="/v1/billing/bills"){
    const body=await bodyJson(request);
    if(Object.hasOwn(body,"couponCode")||Object.hasOwn(body,"discountConfigId"))return json({error:"Discount is configured in Pricing settings and cannot be selected during booking"},400);
    const customerId=required(body.customerId,"customer id"),bookingId=body.bookingId==null?null:required(body.bookingId,"booking id");
    if(!bookingId)return json({error:"A bill must be linked to a booking"},400);
    let candidateCustomer=null,candidateBooking=null,prefixStatements=[];
    const onboarding=body.onboardingBundle==null?null:object(body.onboardingBundle,"onboarding bundle");
    let customerRow,bookingRow,bookingPayload={};
    if(onboarding){
      candidateCustomer=object(onboarding.customer,"onboarding customer");
      candidateBooking=object(onboarding.booking,"onboarding booking");
      if(required(candidateCustomer.id,"onboarding customer id")!==customerId||
         required(candidateBooking.id,"onboarding booking id")!==bookingId||
         required(candidateBooking.customerId,"onboarding booking customer id")!==customerId){
        return json({error:"Onboarding customer and booking IDs must match the bill"},400);
      }
      const [existingCustomer,existingBooking]=await Promise.all([
        env.DB.prepare("SELECT id,payload FROM cloud_customers WHERE user_id=? AND id=?").bind(userId,customerId).first(),
        env.DB.prepare("SELECT id,customer_id,payload FROM cloud_bookings WHERE user_id=? AND id=?").bind(userId,bookingId).first(),
      ]);
      if(existingCustomer&&existingBooking){
        let storedCustomer,storedBooking;
        try{storedCustomer=JSON.parse(existingCustomer.payload);storedBooking=JSON.parse(existingBooking.payload);}catch{return json({error:"Existing onboarding records are invalid"},409);}
        if(existingBooking.customer_id!==customerId||
           !onboardingPayloadMatches(storedCustomer,candidateCustomer)||
           !onboardingPayloadMatches(storedBooking,candidateBooking)){
          return json({error:"Onboarding IDs already belong to different customer or booking data"},409);
        }
        customerRow=existingCustomer;bookingRow=existingBooking;bookingPayload=storedBooking;
        candidateCustomer=storedCustomer;
      }else if(existingCustomer&&!existingBooking){
        let storedCustomer;
        try{storedCustomer=JSON.parse(existingCustomer.payload);}catch{return json({error:"Existing customer record is invalid"},409);}
        if(!onboardingPayloadMatches(storedCustomer,candidateCustomer)){
          return json({error:"Existing customer data does not match the supplied booking bundle"},409);
        }
        if(candidateBooking.closedAt!=null)return json({error:"A new booking must be open"},400);
        const createdAt=nowIso();
        prefixStatements=[
          env.DB.prepare("INSERT INTO cloud_bookings (user_id,id,customer_id,payload,updated_at) VALUES (?,?,?,?,?)").bind(userId,bookingId,customerId,JSON.stringify(candidateBooking),createdAt),
          env.DB.prepare("DELETE FROM cloud_deletions WHERE user_id=? AND entity_type='booking' AND record_id=?").bind(userId,bookingId),
          env.DB.prepare("INSERT INTO cloud_admin_audit_events (user_id,id,entity_type,entity_id,action,reason,before_payload,after_payload,occurred_at) VALUES (?,?,?,?,?,?,?,?,?)")
            .bind(userId,safeId("audit"),"booking",bookingId,"booking_created_with_bill",null,null,JSON.stringify(candidateBooking),createdAt),
        ];
        customerRow=existingCustomer;candidateCustomer=storedCustomer;bookingPayload=candidateBooking;
      }else if(!existingCustomer&&existingBooking){
        return json({error:"Booking ID already exists without its customer record"},409);
      }else{
        if(candidateBooking.closedAt!=null)return json({error:"A new onboarding booking must be open"},400);
        const createdAt=nowIso();
        candidateCustomer=stampOnboardingCustomer(candidateCustomer,createdAt);
        prefixStatements=[
          env.DB.prepare("INSERT INTO cloud_customers (user_id,id,payload,updated_at) VALUES (?,?,?,?)").bind(userId,customerId,JSON.stringify(candidateCustomer),createdAt),
          env.DB.prepare("DELETE FROM cloud_deletions WHERE user_id=? AND entity_type='customer' AND record_id=?").bind(userId,customerId),
          env.DB.prepare("INSERT INTO cloud_bookings (user_id,id,customer_id,payload,updated_at) VALUES (?,?,?,?,?)").bind(userId,bookingId,customerId,JSON.stringify(candidateBooking),createdAt),
          env.DB.prepare("DELETE FROM cloud_deletions WHERE user_id=? AND entity_type='booking' AND record_id=?").bind(userId,bookingId),
        ];
        bookingPayload=candidateBooking;
      }
    }else{
      customerRow=await env.DB.prepare("SELECT id FROM cloud_customers WHERE user_id=? AND id=?").bind(userId,customerId).first();
      if(!customerRow)return json({error:"Customer not found in this owner account"},404);
      bookingRow=await env.DB.prepare("SELECT id,payload FROM cloud_bookings WHERE user_id=? AND id=? AND customer_id=?").bind(userId,bookingId,customerId).first();
      if(!bookingRow)return json({error:"Booking does not belong to this customer"},404);
      try{bookingPayload=JSON.parse(bookingRow.payload);}catch{}
    }
    const bookingType=required(body.bookingType,"booking type");
    if(!["monthly","temporary"].includes(bookingType))return json({error:"Unsupported booking type"},400);
    const idempotencyKey=required(body.idempotencyKey??`bill:${bookingId}:${body.billingPeriodStart}:${body.billingPeriodEnd}`,"bill idempotency key",180);
    const replay=await env.DB.prepare("SELECT id,customer_id,booking_id,pricing_version_id,billing_period_start,billing_period_end,payload,invoice_number,billing_status,payment_status,final_amount_rupees,received_amount_rupees,outstanding_amount_rupees FROM cloud_bills WHERE user_id=? AND idempotency_key=?").bind(userId,idempotencyKey).first();
    if(replay){
      if(!billReplayMatches(replay,{
        customerId,bookingId,pricingVersionId:body.pricingVersionId,planId:body.planId,
        billingPeriodStart:body.billingPeriodStart,billingPeriodEnd:body.billingPeriodEnd,bookingType,
        sundayAddonSelected:body.sundayAddonSelected===true,
        sundayAddonVersionId:body.sundayAddonVersionId,
        expectedFinalAmount:body.expectedFinalAmount,
      }))return json({error:"Bill idempotency key was already used with different customer, booking, pricing, dates or Sunday Add-on details"},409);
      if(body.initialPayment!=null){
        const requestedPayment=object(body.initialPayment,"initial payment");
        const requestedKey=required(requestedPayment.idempotencyKey,"payment idempotency key",160);
        const priorPayment=await env.DB.prepare("SELECT id,bill_id,customer_id,amount_rupees,payment_method,cash_amount_rupees,upi_amount_rupees,reference,paid_at,payload FROM cloud_billing_payments WHERE user_id=? AND idempotency_key=?").bind(userId,requestedKey).first();
        if(!priorPayment||priorPayment.bill_id!==replay.id)return json({error:"Bill already exists without this initial payment; record the payment separately to avoid duplicate billing"},409);
        const requestedAmount=integer(requestedPayment.amount,"initial payment amount",1);
        const requestedMethod=required(requestedPayment.paymentMethod,"payment method",32);
        const requestedCash=integer(requestedPayment.cashAmount??0,"cash payment amount");
        const requestedUpi=integer(requestedPayment.upiAmount??0,"UPI payment amount");
        const requestedPaidAt=requestedPayment.paidAt==null?priorPayment.paid_at:required(requestedPayment.paidAt,"payment date",64);
        const requestedReference=valueOrNull(requestedPayment.reference);
        if(priorPayment.id!==(requestedPayment.id??priorPayment.id)||
          priorPayment.amount_rupees!==requestedAmount||
          priorPayment.payment_method!==requestedMethod||
          priorPayment.cash_amount_rupees!==requestedCash||
          priorPayment.upi_amount_rupees!==requestedUpi||
          priorPayment.paid_at!==requestedPaidAt||
          priorPayment.reference!==requestedReference||
          !sameJsonValue(priorPayment.payload, requestedPayment.snapshot??{})){
          return json({error:"Initial payment idempotency key was reused with different payment details"},409);
        }
      }
      return json({ok:true,id:replay.id,invoiceNumber:replay.invoice_number,billingStatus:replay.billing_status,paymentStatus:replay.payment_status,finalAmount:replay.final_amount_rupees,receivedAmount:replay.received_amount_rupees,outstandingAmount:replay.outstanding_amount_rupees,idempotentReplay:true});
    }
    const requestedPeriodStart=dateOnly(body.billingPeriodStart,"billing period start");
    const versionId=required(body.pricingVersionId,"pricing version id");
    const version=await env.DB.prepare("SELECT id,pricing_scope,status,effective_at,applies_to,payload FROM cloud_pricing_versions WHERE user_id=? AND id=?").bind(userId,versionId).first();
    if(!version||!["published","scheduled"].includes(version.status)||Date.parse(version.effective_at)>requestedPeriodStart.getTime()||version.pricing_scope!==bookingType)return json({error:"A pricing version effective for this billing period is required"},409);
    const pricing=JSON.parse(version.payload),planId=required(body.planId,"plan id");
    if(!await pricingAppliesToBooking(env,userId,version,customerId,bookingId,new Date(body.billingPeriodStart),candidateCustomer))return json({error:"This pricing version is not effective for this customer or billing cycle"},409);
    const plan=(Array.isArray(pricing.plans)?pricing.plans:[]).find(item=>item&&item.id===planId);
    if(!plan)return json({error:"Plan is not present in the selected published pricing version"},400);
    if(plan.active===false)return json({error:"Selected plan is inactive"},409);
    const unitPrice=integer(plan.price,"published plan price");
    let start,end;
    try{start=requestedPeriodStart;end=dateOnly(body.billingPeriodEnd,"billing period end");}
    catch(error){return json({error:error instanceof Error?error.message:"Invalid billing dates"},400);}
    if(onboarding){
      if(!onboardingBookingMatchesPlan(bookingPayload,bookingType,plan)){
        return json({error:"Booking walk count, duration or type does not match the published pricing plan"},409);
      }
      if(bookingType==="temporary"){
        const bookingStart=typeof bookingPayload.startDate==="string"?dateOnly(bookingPayload.startDate.slice(0,10),"temporary booking start date"):null;
        const bookingEnd=typeof bookingPayload.endDate==="string"?dateOnly(bookingPayload.endDate.slice(0,10),"temporary booking end date"):null;
        if(!bookingStart||!bookingEnd||bookingStart.getTime()!==start.getTime()||bookingEnd.getTime()!==end.getTime()){
          return json({error:"Temporary bill dates must exactly match the new booking dates"},409);
        }
      }
    }
    const invoiceDate=new Date(body.invoiceDate??nowIso()),dueDate=body.dueDate?new Date(body.dueDate):null;
    if([invoiceDate,...(dueDate?[dueDate]:[])].some(date=>Number.isNaN(date.getTime()))||end<start)return json({error:"Invalid billing dates"},400);
    let monthlyProfile=null,joiningDate=null,anchorDay=null,nextRenewalDate=null;
    if(bookingType==="monthly"){
      if(!bookingId)return json({error:"Monthly bills must be linked to a booking"},400);
      monthlyProfile=await env.DB.prepare("SELECT * FROM cloud_billing_profiles WHERE user_id=? AND booking_id=?").bind(userId,bookingId).first();
      if(monthlyProfile&&monthlyProfile.status!=="active")return json({error:"Billing profile is not active"},409);
      const bookingStart=Date.parse(bookingPayload.startDate??"");
      joiningDate=monthlyProfile?dateOnly(monthlyProfile.joining_date,"joining date"):Number.isFinite(bookingStart)?dateOnly(new Date(bookingStart).toISOString().slice(0,10),"booking joining date"):start;
      anchorDay=monthlyProfile?monthlyProfile.anchor_day:joiningDate.getUTCDate();
      const expectedStart=monthlyProfile?.next_billing_date?dateOnly(monthlyProfile.next_billing_date,"next billing date"):joiningDate;
      if(start.getTime()!==expectedStart.getTime())return json({error:"Monthly bill must start on the joining date or next renewal date"},409);
      const nextMonth=new Date(Date.UTC(start.getUTCFullYear(),start.getUTCMonth()+1,1));
      nextRenewalDate=anchoredCycleDate(anchorDay,nextMonth.getUTCFullYear(),nextMonth.getUTCMonth());
      const expectedEnd=new Date(nextRenewalDate.getTime()-86400000);
      if(end.getTime()!==expectedEnd.getTime())return json({error:"Monthly billing period must end one day before the anchored next renewal date"},400);
    }
    const calendarDays=Math.floor((end-start)/86400000)+1;
    if(bookingType==="monthly"&&calendarDays>40)return json({error:"Monthly billing period exceeds the expected cycle length"},400);
    if(bookingType==="temporary"){
      if(calendarDays>367)return json({error:"Temporary booking cannot exceed 367 calendar days"},400);
      const bookingStartValue=typeof bookingPayload.startDate==="string"?bookingPayload.startDate.slice(0,10):null;
      const bookingEndValue=typeof bookingPayload.endDate==="string"?bookingPayload.endDate.slice(0,10):null;
      if(bookingStartValue){
        const bookingStart=dateOnly(bookingStartValue,"temporary booking start date");
        if(start<bookingStart)return json({error:"Temporary bill cannot start before the booking start date"},409);
      }
      if(bookingEndValue){
        const bookingEnd=dateOnly(bookingEndValue,"temporary booking end date");
        if(end>bookingEnd)return json({error:"Temporary bill cannot end after the booking end date"},409);
      }
    }
    let billableDays=null,original=unitPrice,holidays=new Set();
    if(bookingType==="temporary"){
      const holidayRows=await env.DB.prepare("SELECT holiday_date FROM cloud_billing_holidays WHERE user_id=? AND active=1 AND holiday_type='additional' AND is_service_day=0 AND applicable_booking_types LIKE ? AND holiday_date>=? AND holiday_date<=?")
        .bind(userId,'%"temporary"%',start.toISOString().slice(0,10),end.toISOString().slice(0,10)).all();
      holidays=new Set((holidayRows.results??[]).map(row=>row.holiday_date));
      billableDays=0;
      for(let day=new Date(Date.UTC(start.getUTCFullYear(),start.getUTCMonth(),start.getUTCDate()));day<=new Date(Date.UTC(end.getUTCFullYear(),end.getUTCMonth(),end.getUTCDate()));day.setUTCDate(day.getUTCDate()+1)){
        const key=day.toISOString().slice(0,10);
        // Sundays are always billable, even when a holiday is also declared.
        if(day.getUTCDay()===0||!holidays.has(key))billableDays++;
      }
      original=unitPrice*billableDays;
      if(!Number.isSafeInteger(original))return json({error:"Temporary bill exceeds supported amount"},400);
    }
    let addon=0,addonVersionId=null,sundayCount=0;
    if(bookingType==="monthly"&&body.sundayAddonSelected===true){
      const sundayVersion=body.sundayAddonVersionId
        ? await env.DB.prepare("SELECT id,version_number,pricing_scope,status,effective_at,applies_to,payload FROM cloud_pricing_versions WHERE user_id=? AND id=?")
            .bind(userId,required(body.sundayAddonVersionId,"Sunday Add-on pricing version id")).first()
        : await latestPricing(env,userId,"sunday_addon");
      if(!sundayVersion||sundayVersion.pricing_scope!=="sunday_addon"||
        !["published","scheduled"].includes(sundayVersion.status)||Date.parse(sundayVersion.effective_at)>start.getTime())
        return json({error:"The quoted Sunday Add-on price version is no longer effective"},409);
      const config=JSON.parse(sundayVersion.payload);
      if(config.enabled!==true||!Array.isArray(config.eligiblePlans)||!config.eligiblePlans.includes(planId))return json({error:"Sunday Add-on is not available for this plan"},409);
      sundayCount=countSundays(start,end);
      addon=config.pricingMethod==="per_sunday"
        ? integer(config.perSundayPrice,"per-Sunday price")*sundayCount
        : integer(config.fixedMonthlyPrice,"fixed monthly price");
      if(!Number.isSafeInteger(addon))return json({error:"Sunday Add-on exceeds supported amount"},400);
      addonVersionId=sundayVersion.id;
    }else if(body.sundayAddonSelected===true&&bookingType!=="monthly"){
      return json({error:"Sunday Add-on applies only to Monthly Membership"},400);
    }
    if(!Number.isSafeInteger(original+addon))return json({error:"Bill exceeds supported amount"},400);
    const discountResult=await resolveDiscount(env,userId,body,customerId,planId,bookingType,original+addon,start.toISOString());
    const discount=discountResult.amount;
    const finalAmount=original+addon-discount;
    if(body.expectedFinalAmount!=null){
      try{
        if(integer(body.expectedFinalAmount,"quoted final amount")!==finalAmount)
          return json({error:"The quote has changed. Refresh the quote before saving this bill."},409);
      }catch(error){return json({error:error instanceof Error?error.message:"Invalid quoted final amount"},400);}
    }
    if((body.receivedAmount??0)!==0)return json({error:"Use initialPayment to atomically record an initial payment"},400);
    const id=required(body.id??safeId("bill"),"bill id");
    let initialPayment=null;
    if(body.initialPayment!=null){
      const value=object(body.initialPayment,"initial payment");
      initialPayment=validateBillingPayment({
        id:value.id??safeId("payment"),billId:id,customerId,
        amount:value.amount,paymentMethod:value.paymentMethod,
        cashAmount:value.cashAmount??0,upiAmount:value.upiAmount??0,
        paidAt:value.paidAt??nowIso(),idempotencyKey:value.idempotencyKey,
        payload:value.snapshot??{},
      });
      const priorPayment=await env.DB.prepare("SELECT id,bill_id FROM cloud_billing_payments WHERE user_id=? AND idempotency_key=?").bind(userId,initialPayment.idempotencyKey).first();
      if(priorPayment)return json({error:priorPayment.bill_id===id?"Initial payment already exists for this bill":"Payment idempotency key has already been used"},409);
    }
    const receivedAmount=initialPayment?.paidAmount??0;
    const outstandingAmount=Math.max(0,finalAmount-receivedAmount);
    const currentPaymentStatus=paymentStatus(finalAmount,receivedAmount);
    const invoiceNumber=body.invoiceNumber?required(body.invoiceNumber,"invoice number",80):"DW-"+invoiceDate.toISOString().slice(0,10).replaceAll("-","")+"-"+id.slice(-8).toUpperCase();
    const billingStatus=body.billingStatus??(initialPayment?(outstandingAmount===0?"paid":"partially_paid"):"generated");
    const allowedBillingStatuses=initialPayment?["paid","partially_paid"]:["generated","pending"];
    if(!allowedBillingStatuses.includes(billingStatus))return json({error:"Billing status must match whether an initial payment was recorded"},400);
    if(initialPayment&&billingStatus!==(outstandingAmount===0?"paid":"partially_paid"))return json({error:"Billing status must match the initial payment balance"},400);
    let standardRateSnapshot=null,standardDailyValue=null,packageSavingsPerDay=0;
    if(bookingType==="temporary"){
      const standardVersion=await latestPricing(env,userId,"standard_rate");
      standardRateSnapshot=standardVersion?JSON.parse(standardVersion.payload):{perWalkRate:100,walkDurationMinutes:30};
      const rate=integer(standardRateSnapshot.perWalkRate,"standard per-walk rate");
      if(standardRateSnapshot.walkDurationMinutes===plan.walkDurationMinutes){
        standardDailyValue=rate*integer(plan.walksPerDay,"walks per day",1);
        if(!Number.isSafeInteger(standardDailyValue))return json({error:"Standard daily value exceeds supported amount"},400);
        packageSavingsPerDay=Math.max(0,standardDailyValue-unitPrice);
        if(billableDays!=null&&!Number.isSafeInteger(packageSavingsPerDay*billableDays))return json({error:"Package savings exceeds supported amount"},400);
      }
    }
    const payment=currentPaymentStatus,created=nowIso(),snapshot={
      ...object(body.snapshot??{},"bill snapshot"),bookingType,planId,planName:plan.name??planId,
      unitPrice,billableDays,originalAmount:original,sundayAddonAmount:addon,
      sundayAddonVersionId:addonVersionId,sundayCount,discountAmount:discount,
      discountConfigId:discountResult.configId,
      sundayAddonSelected:body.sundayAddonSelected===true,
      standardRateSnapshot,standardDailyValue,packageSavingsPerDay,
      packageSavingsTotal:billableDays==null?0:packageSavingsPerDay*billableDays,
      finalAmount,pricingVersionId:versionId,
      additionalHolidayDates:bookingType==="temporary"?Array.from(holidays):[],
    };
    const statements=buildBillWriteStatements({
      env,userId,body,id,customerId,bookingId,planId,invoiceNumber,idempotencyKey,
      start,end,invoiceDate,dueDate,billingStatus,payment,original,addon,discount,
      finalAmount,receivedAmount,outstandingAmount,versionId,snapshot,created,
      initialPayment,bookingType,monthlyProfile,nextRenewalDate,
      joiningDate,anchorDay,addonVersionId,prefixStatements,
    });
    try{await env.DB.batch(statements);}catch(error){return json({error:error instanceof Error?error.message:"Bill could not be created"},409);}
    return json({ok:true,id,invoiceNumber,billingStatus,paymentStatus:payment,originalAmount:original,sundayAddonAmount:addon,discountAmount:discount,finalAmount,receivedAmount,outstandingAmount,billableDays,initialPaymentId:initialPayment?.id??null},201);
  }
  return null;
}
async function handleBillQuote(request,env,userId,url){
  if(request.method!=="POST"||url.pathname!=="/v1/billing/quotes")return null;
  const body=await bodyJson(request);
  if(Object.hasOwn(body,"couponCode")||Object.hasOwn(body,"discountConfigId"))return json({error:"Discount is configured in Pricing settings and cannot be selected during booking"},400);
  const customerId=required(body.customerId,"customer id");
  const bookingId=body.bookingId==null?null:required(body.bookingId,"booking id");
  let quoteBooking=null,monthlyProfile=null;
  if(bookingId){
    quoteBooking=await env.DB.prepare("SELECT id,payload FROM cloud_bookings WHERE user_id=? AND id=? AND customer_id=?").bind(userId,bookingId,customerId).first();
    if(!quoteBooking)return json({error:"Booking does not belong to this customer"},404);
    if(body.bookingType==="monthly"){
      monthlyProfile=await env.DB.prepare("SELECT joining_date,anchor_day,next_billing_date,status FROM cloud_billing_profiles WHERE user_id=? AND booking_id=?").bind(userId,bookingId).first();
    }
  }
  const bookingType=required(body.bookingType,"booking type");
  if(!["monthly","temporary"].includes(bookingType))return json({error:"Unsupported booking type"},400);
  const walksPerDay=integer(body.walksPerDay,"walks per day",1);
  if(walksPerDay>4)return json({error:"Walks per day cannot exceed four"},400);
  const duration=integer(body.walkDurationMinutes,"walk duration",1);
  const start=dateOnly(body.billingPeriodStart,"billing period start");
  let end;
  if(bookingType==="temporary")end=dateOnly(body.billingPeriodEnd,"billing period end");
  else{
    let anchorDay=start.getUTCDate();
    if(monthlyProfile){
      if(monthlyProfile.status!=="active")return json({error:"Billing profile is not active"},409);
      anchorDay=monthlyProfile.anchor_day;
      const expectedStart=dateOnly(monthlyProfile.next_billing_date??monthlyProfile.joining_date,"monthly billing start");
      if(start.getTime()!==expectedStart.getTime())return json({error:"Monthly quote must start on the joining date or next renewal date"},409);
    }else if(quoteBooking){
      try{
        const bookingPayload=JSON.parse(quoteBooking.payload);
        if(bookingPayload.startDate) {
          const joiningDate=dateOnly(String(bookingPayload.startDate).slice(0,10),"booking joining date");
          anchorDay=joiningDate.getUTCDate();
          if(start.getTime()!==joiningDate.getTime())return json({error:"Monthly quote must start on the booking joining date"},409);
        }
      }catch(error){if(String(error?.message??"").includes("Invalid"))return json({error:"Booking joining date is invalid"},409);throw error;}
    }
    const nextMonth=new Date(Date.UTC(start.getUTCFullYear(),start.getUTCMonth()+1,1));
    end=new Date(anchoredCycleDate(anchorDay,nextMonth.getUTCFullYear(),nextMonth.getUTCMonth()).getTime()-86400000);
  }
  if(end<start)return json({error:"Invalid billing period"},400);
  const calendarDays=Math.floor((end-start)/86400000)+1;
  if((bookingType==="monthly"&&calendarDays>40)||(bookingType==="temporary"&&calendarDays>367))return json({error:"Billing period is outside the supported range"},400);
  const rows=await env.DB.prepare("SELECT id,version_number,pricing_scope,status,effective_at,applies_to,payload FROM cloud_pricing_versions WHERE user_id=? AND pricing_scope=? AND status IN ('published','scheduled') AND effective_at<=? ORDER BY effective_at DESC,version_number DESC LIMIT 100")
    .bind(userId,bookingType,start.toISOString()).all();
  const existingCustomer=await env.DB.prepare("SELECT payload FROM cloud_customers WHERE user_id=? AND id=?").bind(userId,customerId).first();
  let candidateCustomer={createdAt:nowIso()};
  if(existingCustomer){
    try{candidateCustomer=JSON.parse(existingCustomer.payload);}
    catch{return json({error:"Customer record is invalid"},409);}
  }
  let selectedVersion=null,selectedPlan=null;
  for(const version of rows.results??[]){
    if(!await pricingAppliesToBooking(env,userId,version,customerId,bookingId,start,existingCustomer?null:candidateCustomer))continue;
    const payload=JSON.parse(version.payload);
    const requestedPlanId=body.planId==null?null:required(body.planId,"plan id");
    const matches=(Array.isArray(payload.plans)?payload.plans:[]).filter(plan=>plan&&plan.active!==false&&Number(plan.walksPerDay)===walksPerDay&&Number(plan.walkDurationMinutes)===duration&&(!requestedPlanId||plan.id===requestedPlanId));
    if(matches.length>1)return json({error:"Published pricing has multiple matching plans; resolve Pricing & Plans first"},409);
    if(matches.length===1){selectedVersion=version;selectedPlan=matches[0];break;}
  }
  if(!selectedVersion||!selectedPlan)return json({error:"No effective published plan matches this walk count and duration. Configure and publish Pricing & Plans first."},409);
  const unitPrice=integer(selectedPlan.price,"published plan price");
  let billableDays=null,originalAmount=unitPrice,holidayDates=[];
  if(bookingType==="temporary"){
    const holidayRows=await env.DB.prepare("SELECT holiday_date FROM cloud_billing_holidays WHERE user_id=? AND active=1 AND holiday_type='additional' AND is_service_day=0 AND applicable_booking_types LIKE ? AND holiday_date>=? AND holiday_date<=?")
      .bind(userId,'%"temporary"%',start.toISOString().slice(0,10),end.toISOString().slice(0,10)).all();
    const holidays=new Set((holidayRows.results??[]).map(row=>row.holiday_date));
    holidayDates=Array.from(holidays);
    billableDays=0;
    for(let day=new Date(start);day<=end;day.setUTCDate(day.getUTCDate()+1)){
      const key=day.toISOString().slice(0,10);
      if(day.getUTCDay()===0||!holidays.has(key))billableDays++;
    }
    originalAmount=unitPrice*billableDays;
  }
  let sundayAddonAmount=0,sundayCount=0,sundayAddonVersionId=null;
  if(bookingType==="monthly"&&body.sundayAddonSelected===true){
    const sundayVersion=await latestPricing(env,userId,"sunday_addon",start.toISOString());
    if(!sundayVersion)return json({error:"Sunday Add-on has no active published price"},409);
    const config=JSON.parse(sundayVersion.payload);
    if(config.enabled!==true||!Array.isArray(config.eligiblePlans)||!config.eligiblePlans.includes(selectedPlan.id))return json({error:"Sunday Add-on is not available for this plan"},409);
    sundayCount=countSundays(start,end);
    sundayAddonAmount=config.pricingMethod==="per_sunday"
      ? integer(config.perSundayPrice,"per-Sunday price")*sundayCount
      : integer(config.fixedMonthlyPrice,"fixed monthly price");
    sundayAddonVersionId=sundayVersion.id;
  }else if(body.sundayAddonSelected===true&&bookingType!=="monthly"){
    return json({error:"Sunday Add-on applies only to Monthly Membership"},400);
  }
  if(!Number.isSafeInteger(originalAmount+sundayAddonAmount))return json({error:"Quoted amount exceeds supported range"},400);
  const discountResult=await resolveDiscount(env,userId,body,customerId,selectedPlan.id,bookingType,originalAmount+sundayAddonAmount,start.toISOString());
  const finalAmount=originalAmount+sundayAddonAmount-discountResult.amount;
  return json({ok:true,bookingType,pricingVersionId:selectedVersion.id,versionNumber:selectedVersion.version_number,planId:selectedPlan.id,planName:selectedPlan.name??selectedPlan.id,walksPerDay,duration,periodStart:start.toISOString().slice(0,10),periodEnd:end.toISOString().slice(0,10),unitPrice,billableDays,holidayDates,originalAmount,sundayAddonAmount,sundayCount,sundayAddonVersionId,discountAmount:discountResult.amount,finalAmount});
}

async function handlePayments(request, env, userId, url) {
  if (request.method === "POST" && url.pathname === "/v1/billing/payments") {
    const body = await bodyJson(request);
    const billId = required(body.billId,"bill id");
    const bill = await env.DB.prepare("SELECT * FROM cloud_bills WHERE user_id=? AND id=?").bind(userId,billId).first();
    if (!bill) return json({error:"Bill not found"},404);
    const id = required(body.id ?? safeId("payment"),"payment id");
    const idem = required(body.idempotencyKey,"payment idempotency key",160);
    const payment = {
      id,billId,customerId:bill.customer_id,amount:body.amount,paymentMethod:body.paymentMethod,
      cashAmount:body.cashAmount??0,upiAmount:body.upiAmount??0,
      paidAt:body.paidAt??nowIso(),idempotencyKey:idem,payload:body.snapshot??{},
    };
    const valid = validateBillingPayment(payment);
    const reference = valueOrNull(body.reference);
    const existing = await env.DB.prepare("SELECT id,bill_id,customer_id,amount_rupees,payment_method,cash_amount_rupees,upi_amount_rupees,reference,paid_at,payload FROM cloud_billing_payments WHERE user_id=? AND idempotency_key=?").bind(userId,idem).first();
    if (existing) {
      const replayRequest={...valid,id:body.id==null?existing.id:valid.id,paidAt:body.paidAt==null?existing.paid_at:valid.paidAt,reference};
      if (!paymentReplayMatches(existing,replayRequest)) return json({error:"Payment idempotency key was already used with different bill or payment details"},409);
      const current=await env.DB.prepare("SELECT received_amount_rupees,outstanding_amount_rupees,payment_status FROM cloud_bills WHERE user_id=? AND id=?").bind(userId,existing.bill_id).first();
      if(!current)return json({error:"Bill not found"},404);
      return json({ok:true,id:existing.id,billId:existing.bill_id,idempotentReplay:true,
        receivedAmount:current.received_amount_rupees,outstandingAmount:current.outstanding_amount_rupees,
        paymentStatus:current.payment_status});
    }
    if (["draft","cancelled","refunded"].includes(bill.billing_status)) return json({error:"Bill must be generated and not cancelled or refunded before collecting payment"},409);
    const updated = nowIso();
    const statements = [
      env.DB.prepare("UPDATE cloud_bills SET received_amount_rupees=received_amount_rupees+?,outstanding_amount_rupees=CASE WHEN refunded_amount_rupees>=final_amount_rupees AND refunded_amount_rupees>=received_amount_rupees+? THEN 0 ELSE MAX(0,final_amount_rupees-(received_amount_rupees+?)+refunded_amount_rupees-adjustment_delta_rupees) END,payment_status=CASE WHEN refunded_amount_rupees>=final_amount_rupees AND refunded_amount_rupees>=received_amount_rupees+? THEN 'refunded' WHEN refunded_amount_rupees>0 THEN 'partially_refunded' WHEN received_amount_rupees+?>final_amount_rupees-adjustment_delta_rupees THEN 'overpaid_review' WHEN received_amount_rupees+?=final_amount_rupees-adjustment_delta_rupees THEN 'paid' WHEN received_amount_rupees+?>0 THEN 'partially_paid' ELSE 'unpaid' END,billing_status=CASE WHEN billing_status IN ('generated','pending','partially_paid','paid','overdue') THEN CASE WHEN refunded_amount_rupees>=final_amount_rupees AND refunded_amount_rupees>=received_amount_rupees+? THEN 'refunded' WHEN MAX(0,final_amount_rupees-(received_amount_rupees+?)+refunded_amount_rupees-adjustment_delta_rupees)=0 THEN 'paid' WHEN received_amount_rupees+?>0 THEN 'partially_paid' ELSE 'pending' END ELSE billing_status END,updated_at=? WHERE user_id=? AND id=? AND updated_at=? AND received_amount_rupees=? AND refunded_amount_rupees=? AND outstanding_amount_rupees=? AND billing_status IN ('generated','pending','partially_paid','paid','overdue')")
        .bind(valid.paidAmount,valid.paidAmount,valid.paidAmount,valid.paidAmount,valid.paidAmount,valid.paidAmount,valid.paidAmount,valid.paidAmount,valid.paidAmount,valid.paidAmount,updated,userId,billId,bill.updated_at,bill.received_amount_rupees,bill.refunded_amount_rupees,bill.outstanding_amount_rupees),
      env.DB.prepare("INSERT INTO cloud_billing_payments (user_id,id,bill_id,customer_id,amount_rupees,payment_method,cash_amount_rupees,upi_amount_rupees,reference,paid_at,idempotency_key,payload,created_at) SELECT ?,?,?,?,?,?,?,?,?,?,?,?,? WHERE changes()=1 AND EXISTS (SELECT 1 FROM cloud_bills WHERE user_id=? AND id=? AND updated_at=?)")
        .bind(userId,id,billId,bill.customer_id,valid.paidAmount,valid.method,valid.cash,valid.upi,reference,valid.paidAt,idem,JSON.stringify(valid.payload),updated,userId,billId,updated),
      env.DB.prepare("INSERT INTO cloud_admin_audit_events (user_id,id,entity_type,entity_id,action,reason,before_payload,after_payload,occurred_at) SELECT ?,?,?,?,?,?,?,?,? WHERE changes()=1 AND EXISTS (SELECT 1 FROM cloud_bills WHERE user_id=? AND id=? AND updated_at=?)")
        .bind(userId,safeId("audit"),"bill",billId,"payment_recorded",null,JSON.stringify({received:bill.received_amount_rupees,outstanding:bill.outstanding_amount_rupees}),JSON.stringify({paymentId:id,amount:valid.paidAmount,method:valid.method}),updated,userId,billId,updated),
    ];
    let results;
    try { results=await env.DB.batch(statements); } catch(error) { return json({error:error instanceof Error?error.message:"Payment could not be recorded"},409); }
    if((results?.[0]?.meta?.changes??0)!==1)return json({error:"Bill changed while recording payment. Refresh the invoice and retry."},409);
    const recorded=await env.DB.prepare("SELECT id FROM cloud_billing_payments WHERE user_id=? AND id=?").bind(userId,id).first();
    if(!recorded)return json({error:"Bill changed while recording payment. Refresh the invoice and retry."},409);
    const current=await env.DB.prepare("SELECT received_amount_rupees,outstanding_amount_rupees,payment_status FROM cloud_bills WHERE user_id=? AND id=?").bind(userId,billId).first();
    return json({ok:true,id,billId,receivedAmount:current.received_amount_rupees,outstandingAmount:current.outstanding_amount_rupees,paymentStatus:current.payment_status},201);
  }
  if(request.method==="GET"&&url.pathname.startsWith("/v1/billing/invoices/")){
    const billId=decodeURIComponent(url.pathname.slice("/v1/billing/invoices/".length));
    if(!billId||billId.includes("/"))return json({error:"Invalid invoice id"},400);
    const bill=await env.DB.prepare("SELECT * FROM cloud_bills WHERE user_id=? AND id=?").bind(userId,billId).first();
    if(!bill)return json({error:"Invoice not found"},404);
    const customerRow=await env.DB.prepare("SELECT payload FROM cloud_customers WHERE user_id=? AND id=?").bind(userId,bill.customer_id).first();
    let customer={};try{customer=customerRow?JSON.parse(customerRow.payload):{};}catch{}
    const [payments,adjustments,auditEvents]=await Promise.all([
      env.DB.prepare("SELECT id,amount_rupees,payment_method,cash_amount_rupees,upi_amount_rupees,reference,paid_at,payload FROM cloud_billing_payments WHERE user_id=? AND bill_id=? ORDER BY paid_at,id").bind(userId,billId).all(),
      env.DB.prepare("SELECT id,adjustment_type,amount_rupees,reason,created_at,payload FROM cloud_billing_adjustments WHERE user_id=? AND bill_id=? ORDER BY created_at,id").bind(userId,billId).all(),
      env.DB.prepare("SELECT id,action,reason,before_payload,after_payload,occurred_at FROM cloud_admin_audit_events WHERE user_id=? AND entity_type='bill' AND entity_id=? ORDER BY occurred_at,id").bind(userId,billId).all(),
    ]);
    const paymentLedgerTotal=(payments.results??[]).reduce((sum,row)=>sum+Number(row.amount_rupees??0),0);
    const refundLedgerTotal=(adjustments.results??[]).filter(row=>row.adjustment_type==="refund").reduce((sum,row)=>sum+Number(row.amount_rupees??0),0);
    const paymentLedgerDifference=Number(bill.received_amount_rupees??0)-paymentLedgerTotal;
    const refundLedgerDifference=Number(bill.refunded_amount_rupees??0)-refundLedgerTotal;
    const reconciliation={paymentLedgerTotal,refundLedgerTotal,paymentLedgerDifference,refundLedgerDifference,isBalanced:paymentLedgerDifference===0&&refundLedgerDifference===0};
    return json({ok:true,invoice:{
      id:bill.id,invoiceNumber:bill.invoice_number,customerId:bill.customer_id,customerName:customer.name??"",customerPhone:customer.phone??"",petName:customer.petName??"",bookingId:bill.booking_id,
      billingPeriodStart:bill.billing_period_start,billingPeriodEnd:bill.billing_period_end,
      invoiceDate:bill.invoice_date,dueDate:bill.due_date,billingStatus:bill.billing_status,
      paymentStatus:bill.payment_status,originalAmount:bill.original_amount_rupees,
      sundayAddonAmount:bill.sunday_addon_rupees,discountAmount:bill.discount_rupees,
      finalAmount:bill.final_amount_rupees,receivedAmount:bill.received_amount_rupees,
      refundedAmount:bill.refunded_amount_rupees,adjustmentDelta:bill.adjustment_delta_rupees,
      outstandingAmount:bill.outstanding_amount_rupees,pricingVersionId:bill.pricing_version_id,
      snapshot:JSON.parse(bill.payload),
      payments:(payments.results??[]).map(row=>({id:row.id,amount:row.amount_rupees,method:row.payment_method,cashAmount:row.cash_amount_rupees,upiAmount:row.upi_amount_rupees,reference:row.reference,paidAt:row.paid_at,details:JSON.parse(row.payload)})),
      adjustments:(adjustments.results??[]).map(row=>({id:row.id,type:row.adjustment_type,amount:row.amount_rupees,reason:row.reason,createdAt:row.created_at,details:JSON.parse(row.payload)})),
      auditEvents:(auditEvents.results??[]).map(row=>({id:row.id,action:row.action,reason:row.reason,occurredAt:row.occurred_at,before:row.before_payload?JSON.parse(row.before_payload):null,after:row.after_payload?JSON.parse(row.after_payload):null})),
      reconciliation,
    }});
  }
  if (request.method === "GET" && url.pathname === "/v1/billing/payments") {
    const billId = url.searchParams.get("billId");
    if (!billId) return json({error:"billId is required"},400);
    const rows = await env.DB.prepare("SELECT id,amount_rupees,payment_method,cash_amount_rupees,upi_amount_rupees,reference,paid_at,payload FROM cloud_billing_payments WHERE user_id=? AND bill_id=? ORDER BY paid_at")
      .bind(userId,billId).all();
    return json({ok:true,payments:(rows.results??[]).map(row=>({...row,amount:row.amount_rupees,paymentMethod:row.payment_method,cashAmount:row.cash_amount_rupees,upiAmount:row.upi_amount_rupees,paidAt:row.paid_at,snapshot:JSON.parse(row.payload)}))});
  }
  return null;
}
async function handleAdjustments(request,env,userId,url){
  if(request.method!=="POST"||url.pathname!=="/v1/billing/adjustments")return null;
  const body=await bodyJson(request),valid=validateBillingAdjustment(body);
  const bill=await env.DB.prepare("SELECT * FROM cloud_bills WHERE user_id=? AND id=?").bind(userId,valid.billId).first();
  if(!bill)return json({error:"Bill not found"},404);
  const prior=await env.DB.prepare("SELECT id,bill_id,adjustment_type,amount_rupees,reason,payload FROM cloud_billing_adjustments WHERE user_id=? AND idempotency_key=?").bind(userId,valid.idempotencyKey).first();
  if(prior){
    if(!adjustmentReplayMatches(prior,valid))return json({error:"Adjustment idempotency key was already used with different bill or adjustment details"},409);
    return json({ok:true,id:prior.id,billId:prior.bill_id,idempotentReplay:true});
  }
  try{validateAdjustmentAgainstBill(bill,valid.type,valid.amount);}
  catch(error){return json({error:error instanceof Error?error.message:"Invalid adjustment for bill"},409);}
  const refundDelta=valid.type==="refund"?valid.amount:0;
  if(refundDelta>bill.received_amount_rupees-bill.refunded_amount_rupees)return json({error:"Refund exceeds net amount received"},409);
  let adjustmentDelta=valid.type==="credit"?valid.amount:valid.type==="debit"?-valid.amount:0;
  if(valid.type==="reversal"){
    const originalId=required(valid.payload.reversesAdjustmentId,"adjustment to reverse",160);
    const original=await env.DB.prepare("SELECT id,bill_id,adjustment_type,amount_rupees FROM cloud_billing_adjustments WHERE user_id=? AND id=? AND bill_id=?")
      .bind(userId,originalId,valid.billId).first();
    if(!original||!["credit","debit"].includes(original.adjustment_type))
      return json({error:"A reversal must reference an existing credit or debit adjustment on this bill"},409);
    const reversed=await env.DB.prepare("SELECT COALESCE(SUM(amount_rupees),0) AS amount FROM cloud_billing_adjustments WHERE user_id=? AND bill_id=? AND adjustment_type='reversal' AND json_extract(payload,'$.reversesAdjustmentId')=?")
      .bind(userId,valid.billId,originalId).first();
    if(valid.amount>original.amount_rupees-(reversed?.amount??0))
      return json({error:"Reversal amount exceeds the remaining original adjustment"},409);
    try{adjustmentDelta=adjustmentReversalDelta(original.adjustment_type,valid.amount);}
    catch(error){return json({error:error instanceof Error?error.message:"Invalid adjustment reversal"},400);}
  }
  const newRefund=bill.refunded_amount_rupees+refundDelta;
  const newAdjustment=bill.adjustment_delta_rupees+adjustmentDelta;
  const netReceived=bill.received_amount_rupees-newRefund;
  const effectiveDue=bill.final_amount_rupees-newAdjustment;
  const fullyRefunded=isFullyRefunded(bill.final_amount_rupees,bill.received_amount_rupees,newRefund);
  const outstanding=fullyRefunded?0:Math.max(0,effectiveDue-netReceived);
  const payStatus=refundDelta>0
    ? (fullyRefunded?"refunded":"partially_refunded")
    : (netReceived>effectiveDue?"overpaid_review":netReceived===effectiveDue?"paid":netReceived===0?"unpaid":"partially_paid");
  const billStatus=fullyRefunded?"refunded":outstanding===0?"paid":netReceived>0?"partially_paid":"pending";
  const created=nowIso();
  const statements=[
    env.DB.prepare("UPDATE cloud_bills SET adjustment_delta_rupees=?,refunded_amount_rupees=?,outstanding_amount_rupees=?,payment_status=?,billing_status=CASE WHEN billing_status IN ('generated','pending','partially_paid','paid','overdue') THEN ? ELSE billing_status END,updated_at=? WHERE user_id=? AND id=? AND updated_at=? AND adjustment_delta_rupees=? AND refunded_amount_rupees=? AND received_amount_rupees=? AND outstanding_amount_rupees=?")
      .bind(newAdjustment,newRefund,outstanding,payStatus,billStatus,created,userId,valid.billId,bill.updated_at,bill.adjustment_delta_rupees,bill.refunded_amount_rupees,bill.received_amount_rupees,bill.outstanding_amount_rupees),
    env.DB.prepare("INSERT INTO cloud_billing_adjustments (user_id,id,bill_id,adjustment_type,amount_rupees,reason,idempotency_key,payload,created_at) SELECT ?,?,?,?,?,?,?,?,? WHERE changes()=1 AND EXISTS (SELECT 1 FROM cloud_bills WHERE user_id=? AND id=? AND updated_at=?)")
      .bind(userId,valid.id,valid.billId,valid.type,valid.amount,valid.reason,valid.idempotencyKey,JSON.stringify(valid.payload),created,userId,valid.billId,created),
    env.DB.prepare("INSERT INTO cloud_admin_audit_events (user_id,id,entity_type,entity_id,action,reason,before_payload,after_payload,occurred_at) SELECT ?,?,?,?,?,?,?,?,? WHERE changes()=1 AND EXISTS (SELECT 1 FROM cloud_bills WHERE user_id=? AND id=? AND updated_at=?)")
      .bind(userId,safeId("audit"),"bill",valid.billId,"adjustment_"+valid.type,valid.reason,JSON.stringify({outstanding:bill.outstanding_amount_rupees,paymentStatus:bill.payment_status}),JSON.stringify({adjustmentId:valid.id,amount:valid.amount,outstanding,paymentStatus:payStatus}),created,userId,valid.billId,created),
  ];
  let results;
  try{results=await env.DB.batch(statements);}catch(error){return json({error:error instanceof Error?error.message:"Adjustment could not be recorded"},409);}
  if((results?.[0]?.meta?.changes??0)!==1)return json({error:"Bill changed during this adjustment. Refresh the invoice and retry."},409);
  const recorded=await env.DB.prepare("SELECT id FROM cloud_billing_adjustments WHERE user_id=? AND id=?").bind(userId,valid.id).first();
  if(!recorded)return json({error:"Bill changed during this adjustment. Refresh the invoice and retry."},409);
  return json({ok:true,id:valid.id,billId:valid.billId,adjustmentType:valid.type,outstandingAmount:outstanding,paymentStatus:payStatus},201);
}
async function handleHolidays(request,env,userId,url){
  if(request.method==="GET"&&url.pathname==="/v1/billing/holidays"){
    const from=url.searchParams.get("from"),to=url.searchParams.get("to");
    let query="SELECT * FROM cloud_billing_holidays WHERE user_id=?",args=[userId];
    if(from){query+=" AND holiday_date>=?";args.push(from);}
    if(to){query+=" AND holiday_date<=?";args.push(to);}
    query+=" ORDER BY holiday_date LIMIT 500";
    const rows=await env.DB.prepare(query).bind(...args).all();
    return json({ok:true,holidays:(rows.results??[]).map(row=>({id:row.id,date:row.holiday_date,name:row.name,reason:row.reason,holidayType:row.holiday_type,applicableBookingTypes:JSON.parse(row.applicable_booking_types),isServiceDay:row.is_service_day===1,active:row.active===1}))});
  }
  const holidayUpdatePrefix="/v1/billing/holidays/";
  if(request.method==="POST"&&url.pathname.startsWith(holidayUpdatePrefix)){
    const id=decodeURIComponent(url.pathname.slice(holidayUpdatePrefix.length));
    if(!id||id.includes("/"))return json({error:"Invalid holiday id"},400);
    const prior=await env.DB.prepare("SELECT * FROM cloud_billing_holidays WHERE user_id=? AND id=?").bind(userId,id).first();
    if(!prior)return json({error:"Holiday not found"},404);
    const body=await bodyJson(request);
    const date=body.date??prior.holiday_date,name=body.name??prior.name,type=body.holidayType??prior.holiday_type;
    try{dateOnly(date,"holiday date");}catch{return json({error:"Invalid holiday date"},400);}
    if(!["additional","special_service"].includes(type))return json({error:"Invalid holiday type"},400);
    const applicable=body.applicableBookingTypes??JSON.parse(prior.applicable_booking_types);
    if(!Array.isArray(applicable)||!applicable.length||applicable.some(value=>!["monthly","temporary"].includes(value)))return json({error:"Select valid applicable booking types"},400);
    const isServiceDay=body.isServiceDay===undefined?prior.is_service_day===1:body.isServiceDay===true;
    const active=body.active===undefined?prior.active===1:body.active===true;
    const updated=nowIso();
    try{
      await env.DB.batch([
        env.DB.prepare("UPDATE cloud_billing_holidays SET holiday_date=?,name=?,reason=?,holiday_type=?,applicable_booking_types=?,is_service_day=?,active=?,updated_at=? WHERE user_id=? AND id=?")
          .bind(date,required(name,"holiday name",120),body.reason??prior.reason,type,JSON.stringify([...new Set(applicable)]),isServiceDay?1:0,active?1:0,updated,userId,id),
        env.DB.prepare("INSERT INTO cloud_admin_audit_events (user_id,id,entity_type,entity_id,action,reason,before_payload,after_payload,occurred_at) VALUES (?,?,?,?,?,?,?,?,?)")
          .bind(userId,safeId("audit"),"holiday",id,"holiday_updated",body.reason??null,JSON.stringify(prior),JSON.stringify({date,name,type,applicable,isServiceDay,active}),updated),
      ]);
    }catch(error){return json({error:error instanceof Error?error.message:"Holiday update failed"},409);}
    return json({ok:true,id,date,active},200);
  }
  if(request.method==="POST"&&url.pathname==="/v1/billing/holidays"){
    const body=await bodyJson(request),id=required(body.id??safeId("holiday"),"holiday id");
    const date=required(body.date,"holiday date",10);
    try{dateOnly(date,"holiday date");}catch{return json({error:"Invalid holiday date"},400);}
    const name=required(body.name,"holiday name",120),type=required(body.holidayType,"holiday type");
    if(!["additional","special_service"].includes(type))return json({error:"Invalid holiday type"},400);
    const applicable=Array.isArray(body.applicableBookingTypes)?body.applicableBookingTypes:[];
    if(!applicable.length||applicable.some(value=>!["monthly","temporary"].includes(value)))return json({error:"Select valid applicable booking types"},400);
    const isServiceDay=body.isServiceDay===true,active=body.active!==false,created=nowIso();
    try{
      await env.DB.batch([
        env.DB.prepare("INSERT INTO cloud_billing_holidays (user_id,id,holiday_date,name,reason,holiday_type,applicable_booking_types,is_service_day,active,created_at,updated_at) VALUES (?,?,?,?,?,?,?,?,?,?,?)")
          .bind(userId,id,date,name,body.reason??null,type,JSON.stringify([...new Set(applicable)]),isServiceDay?1:0,active?1:0,created,created),
        env.DB.prepare("INSERT INTO cloud_admin_audit_events (user_id,id,entity_type,entity_id,action,reason,before_payload,after_payload,occurred_at) VALUES (?,?,?,?,?,?,?,?,?)")
          .bind(userId,safeId("audit"),"holiday",id,"holiday_created",body.reason??null,null,JSON.stringify({date,name,type,applicable,isServiceDay,active}),created),
      ]);
    }catch(error){return json({error:error instanceof Error?error.message:"Holiday could not be saved"},409);}
    return json({ok:true,id,date,active},201);
  }
  return null;
}
async function handleDiscounts(request,env,userId,url){
  if(request.method==="GET"&&url.pathname==="/v1/billing/discounts"){
    const rows=await env.DB.prepare("SELECT id,status,effective_at,expires_at,payload,created_at FROM cloud_discount_configs WHERE user_id=? ORDER BY created_at DESC LIMIT 200").bind(userId).all();
    return json({ok:true,discounts:(rows.results??[]).map(row=>({id:row.id,status:row.status,effectiveAt:row.effective_at,expiresAt:row.expires_at,config:JSON.parse(row.payload),createdAt:row.created_at}))});
  }
  const statusPrefix="/v1/billing/discounts/";
  if(request.method==="POST"&&url.pathname.startsWith(statusPrefix)){
    const id=decodeURIComponent(url.pathname.slice(statusPrefix.length));
    if(!id||id.includes("/"))return json({error:"Invalid discount id"},400);
    const body=await bodyJson(request),status=required(body.status,"discount status");
    if(!["draft","active","inactive","scheduled"].includes(status))return json({error:"Invalid discount status"},400);
    const prior=await env.DB.prepare("SELECT * FROM cloud_discount_configs WHERE user_id=? AND id=?").bind(userId,id).first();
    if(!prior)return json({error:"Discount not found"},404);
    const updated=nowIso();
    await env.DB.batch([
      env.DB.prepare("UPDATE cloud_discount_configs SET status=?,updated_at=? WHERE user_id=? AND id=?").bind(status,updated,userId,id),
      env.DB.prepare("INSERT INTO cloud_admin_audit_events (user_id,id,entity_type,entity_id,action,reason,before_payload,after_payload,occurred_at) VALUES (?,?,?,?,?,?,?,?,?)")
        .bind(userId,safeId("audit"),"discount",id,"discount_status_changed",body.reason??null,JSON.stringify({status:prior.status}),JSON.stringify({status}),updated),
    ]);
    return json({ok:true,id,status});
  }
  if(request.method==="POST"&&url.pathname==="/v1/billing/discounts"){
    const body=await bodyJson(request);
    const id=required(body.id??safeId("discount"),"discount id");
    const status=required(body.status??"draft","discount status");
    if(!["draft","active","inactive","scheduled"].includes(status))return json({error:"Invalid discount status"},400);
    const config=object(body.config,"discount configuration");
    if(!["percentage","fixed"].includes(config.discountType))return json({error:"Invalid discount type"},400);
    integer(config.discountValue,"discount value",1);
    if(config.discountType==="percentage"&&config.discountValue>10000)return json({error:"Discount percentage exceeds 100%"},400);
    if(config.maximumDiscount!=null)integer(config.maximumDiscount,"maximum discount");
    if(config.minimumBill!=null)integer(config.minimumBill,"minimum bill");
    if(config.planIds!=null&&(!Array.isArray(config.planIds)||config.planIds.some(id=>typeof id!=="string")))return json({error:"Invalid eligible plans"},400);
    if(config.bookingTypes!=null&&(!Array.isArray(config.bookingTypes)||config.bookingTypes.some(type=>!["monthly","temporary"].includes(type))))return json({error:"Invalid eligible booking types"},400);
    const effectiveRaw=required(body.effectiveAt??nowIso(),"discount effective date",80);
    const expiresRaw=body.expiresAt==null?null:required(body.expiresAt,"discount expiry date",80);
    let effectiveAt,expiresAt;
    try{
      dateOnly(effectiveRaw.slice(0,10),"discount effective date");
      effectiveAt=new Date(effectiveRaw);
      if(expiresRaw!=null){
        dateOnly(expiresRaw.slice(0,10),"discount expiry date");
        expiresAt=new Date(expiresRaw);
      }
    }catch{return json({error:"Invalid discount dates"},400);}
    if(Number.isNaN(effectiveAt.getTime())||(expiresAt&&Number.isNaN(expiresAt.getTime()))||(expiresAt&&expiresAt<effectiveAt))return json({error:"Invalid discount dates"},400);
    const created=nowIso();
    const payload={...config};
    try{
      await env.DB.batch([
        env.DB.prepare("INSERT INTO cloud_discount_configs (user_id,id,status,effective_at,expires_at,payload,created_at,updated_at) VALUES (?,?,?,?,?,?,?,?)")
          .bind(userId,id,status,effectiveAt.toISOString(),expiresAt?.toISOString()??null,JSON.stringify(payload),created,created),
        env.DB.prepare("INSERT INTO cloud_admin_audit_events (user_id,id,entity_type,entity_id,action,reason,before_payload,after_payload,occurred_at) VALUES (?,?,?,?,?,?,?,?,?)")
          .bind(userId,safeId("audit"),"discount",id,"discount_created",body.reason??null,null,JSON.stringify({status,effectiveAt:effectiveAt.toISOString(),expiresAt:expiresAt?.toISOString()??null,config:payload}),created),
      ]);
    }catch(error){return json({error:error instanceof Error?error.message:"Discount could not be saved"},409);}
    return json({ok:true,id,status,effectiveAt:effectiveAt.toISOString()},201);
  }
  return null;
}
export async function handleBillingRequest(request, env, session, url) {
  const userId = session.user_id;
  try {
    const handlers=[handlePricing,handleBillingProfiles,handleBillingSummary,handleBillQuote,handleBills,handlePayments,handleAdjustments,handleHolidays,handleDiscounts];
    for(const handler of handlers) {
      const response=await handler(request,env,userId,url);
      if(response) return response;
    }
    return null;
  } catch(error) {
    return json({error:error instanceof Error?error.message:"Billing request failed"},400);
  }
}
