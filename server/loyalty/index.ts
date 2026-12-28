// دالة السيرفر loyalty: برنامج نقاط مول أوف كركوك.
// /c/* للزبون، /b/* للبراند، /m/* للمدير. كل الأخطاء {error: رسالة عربية, code}.
import { createClient } from "npm:@supabase/supabase-js@2";
import { normPhone, pointsToSpend, isPhotoTooBig } from "./rules.ts";
import { sendOtpiq } from "./otp.ts";
import { sha, rnd, customerOf, brandOf, isManager } from "./auth.ts";

const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const SRK_TAIL = (Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") || "").slice(-24);
const OTPIQ_KEY = Deno.env.get("OTPIQ_API_KEY") || "";
const TEST = Deno.env.get("LOY_TEST") === "1";
const BUCKET = "loyalty";

const CORS = { "access-control-allow-origin": "*", "access-control-allow-headers": "authorization,content-type,apikey,x-client-info", "access-control-allow-methods": "GET,POST,OPTIONS" };
const J = (o: unknown, s = 200) => new Response(JSON.stringify(o), { status: s, headers: { ...CORS, "content-type": "application/json; charset=utf-8" } });
const E = (msg: string, code: string, s = 400, extra: Record<string, unknown> = {}) => J({ error: msg, code, ...extra }, s);
const str = (v: unknown, max = 500) => (v == null ? "" : String(v)).trim().slice(0, max);
// يحوّل الأرقام العربية (٠-٩) والفارسية (۰-۹) إلى إنكليزية
const ascii = (s: string) => s.replace(/[\u0660-\u0669]/g, (c) => String(c.charCodeAt(0) - 0x660)).replace(/[\u06F0-\u06F9]/g, (c) => String(c.charCodeAt(0) - 0x6F0));
const int = (v: unknown) => { const n = Number(typeof v === "string" ? ascii(v).replace(/[,\s]/g, "") : v); return Number.isInteger(n) ? n : NaN; };
const maskPhone = (p: string) => p.slice(0, 4) + "****" + p.slice(-3);

async function settings() {
  const { data } = await sb.from("loy_settings").select("*").eq("id", 1).single();
  return data as { iqd_per_point: number; point_value_iqd: number; daily_receipt_limit: number; photo_days: number; points_expire: boolean; test_otp?: boolean };
}
async function balance(customerId: string) {
  const { data } = await sb.from("loy_balances").select("points").eq("customer_id", customerId).maybeSingle();
  return data?.points ?? 0;
}
function decodeImage(b64: unknown): Uint8Array | null {
  const s = String(b64 || "").replace(/^data:[^,]*,/, "");
  if (!s) return null;
  try { return Uint8Array.from(atob(s), (c) => c.charCodeAt(0)); } catch { return null; }
}
async function upload(path: string, bytes: Uint8Array) {
  const { error } = await sb.storage.from(BUCKET).upload(path, bytes, { contentType: "image/jpeg", upsert: true });
  if (error) throw new Error("upload: " + error.message);
}
async function signed(paths: (string | null | undefined)[]): Promise<Record<string, string>> {
  const ps = [...new Set(paths.filter(Boolean) as string[])];
  if (!ps.length) return {};
  const { data } = await sb.storage.from(BUCKET).createSignedUrls(ps, 3600);
  const out: Record<string, string> = {};
  for (const d of data || []) if (d.signedUrl && d.path) out[d.path] = d.signedUrl;
  return out;
}
// تمسح صور الوصولات الأقدم من photo_days وتبقي السجل. تشتغل ويا قوائم الوصولات.
async function cleanupPhotos() {
  const s = await settings();
  const cut = new Date(Date.now() - s.photo_days * 864e5).toISOString();
  const { data } = await sb.from("loy_receipts").select("id,photo_path").not("photo_path", "is", null).lt("created_at", cut).limit(200);
  if (!data?.length) return;
  await sb.storage.from(BUCKET).remove(data.map((r) => r.photo_path!));
  await sb.from("loy_receipts").update({ photo_path: null }).in("id", data.map((r) => r.id));
}
// بداية اليوم بتوقيت بغداد (UTC+3).
const baghdadDayStart = () => { const n = new Date(Date.now() + 3 * 3600e3); n.setUTCHours(0, 0, 0, 0); return new Date(n.getTime() - 3 * 3600e3).toISOString(); };

async function brandsInfo(ids: string[]) {
  if (!ids.length) return {} as Record<string, { name: string; logo_path: string | null }>;
  const [{ data: g }, { data: b }] = await Promise.all([
    sb.from("gate_shops").select("id,shop").in("id", ids),
    sb.from("loy_brands").select("shop_id,display_name,logo_path").in("shop_id", ids),
  ]);
  const out: Record<string, { name: string; logo_path: string | null }> = {};
  for (const x of g || []) out[x.id] = { name: x.shop, logo_path: null };
  for (const x of b || []) out[x.shop_id] = { name: x.display_name || out[x.shop_id]?.name || "", logo_path: x.logo_path };
  return out;
}
async function postsList(filter: { kind?: string; shop?: string; activeOnly: boolean }) {
  let q = sb.from("loy_posts").select("*").eq("deleted", false).order("created_at", { ascending: false }).limit(100);
  if (filter.kind) q = q.eq("kind", filter.kind);
  if (filter.shop) q = q.eq("shop_id", filter.shop);
  if (filter.activeOnly) q = q.or(`ends_at.is.null,ends_at.gt.${new Date().toISOString()}`);
  const { data } = await q;
  const rows = data || [];
  const info = await brandsInfo([...new Set(rows.map((r) => r.shop_id).filter(Boolean))]);
  const urls = await signed(rows.map((r) => r.image_path));
  return rows.map((r) => ({ id: r.id, kind: r.kind, shop_id: r.shop_id, brand: r.shop_id ? info[r.shop_id]?.name || "" : "مول أوف كركوك",
    title: r.title, body: r.body, image_url: r.image_path ? urls[r.image_path] || null : null, ends_at: r.ends_at, created_at: r.created_at }));
}
// إنشاء/تعديل/حذف منشور (مول أو براند).
async function savePost(body: any, kind: "mall" | "brand", shopId: string | null) {
  const action = str(body.action, 10) || "create";
  if (action === "delete") {
    let q = sb.from("loy_posts").update({ deleted: true }).eq("id", str(body.id, 40)).eq("kind", kind);
    q = shopId ? q.eq("shop_id", shopId) : q.is("shop_id", null);
    await q; return J({ ok: true });
  }
  const title = str(body.title, 120), text = str(body.body, 2000);
  if (!title) return E("اكتب عنوان", "no_title");
  const ends_at = body.ends_at ? new Date(String(body.ends_at)) : null;
  if (ends_at && isNaN(ends_at.getTime())) return E("تاريخ الانتهاء غير صحيح", "bad_date");
  const row: Record<string, unknown> = { title, body: text, ends_at: ends_at?.toISOString() ?? null };
  let id = str(body.id, 40);
  if (action === "update") {
    let q = sb.from("loy_posts").update(row).eq("id", id).eq("kind", kind);
    q = shopId ? q.eq("shop_id", shopId) : q.is("shop_id", null);
    const { data } = await q.select("id");
    if (!data?.length) return E("المنشور غير موجود", "not_found", 404);
  } else {
    const { data, error } = await sb.from("loy_posts").insert({ ...row, kind, shop_id: shopId }).select("id").single();
    if (error) return E("تعذر الحفظ", "db", 500);
    id = data.id;
  }
  if (body.image_b64) {
    const bytes = decodeImage(body.image_b64);
    if (!bytes) return E("الصورة غير صالحة", "bad_image");
    if (isPhotoTooBig(bytes.length)) return E("الصورة كبيرة، الحد 1.5 ميغا", "too_big");
    const path = `posts/${id}.jpg`;
    await upload(path, bytes);
    await sb.from("loy_posts").update({ image_path: path }).eq("id", id);
  }
  return J({ ok: true, id });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: CORS });
  try {
    const url = new URL(req.url);
    const i = url.pathname.indexOf("/loyalty");
    const path = (i >= 0 ? url.pathname.slice(i + 8) : url.pathname).replace(/\/+$/, "") || "/";
    const q = url.searchParams;
    const body: any = req.method === "POST" ? await req.json().catch(() => ({})) : {};

    if (path === "/ping") return J({ ok: true });

    // ================= الزبون: الدخول =================
    if (path === "/c/otp" && req.method === "POST") {
      const phone = normPhone(ascii(str(body.phone, 30)));
      if (!phone) return E("رقم الموبايل غير صحيح", "bad_phone");
      // وضع التجربة: من المتغير LOY_TEST أو من loy_settings.test_otp (يتحكم بيه المدير)
      const testMode = TEST || !!(await settings()).test_otp;
      if (!OTPIQ_KEY && !testMode) return E("خدمة الرسائل غير مفعّلة بعد", "otp_off", 503);
      const { data: last } = await sb.from("loy_otps").select("sent_at").eq("phone", phone).maybeSingle();
      if (last && Date.now() - new Date(last.sent_at).getTime() < 60_000) return E("انتظر دقيقة قبل ما تطلب رمز جديد", "wait", 429);
      const { count } = await sb.from("loy_otp_log").select("id", { count: "exact", head: true }).eq("phone", phone).gte("at", new Date(Date.now() - 3600e3).toISOString());
      if ((count || 0) >= 5) return E("طلبت رموز كثيرة، حاول بعد ساعة", "too_many", 429);
      const n = new Uint32Array(1); crypto.getRandomValues(n);
      const code = String(100000 + (n[0] % 900000));
      await sb.from("loy_otps").upsert({ phone, code_hash: await sha(`${phone}|${code}|${SRK_TAIL}`), expires_at: new Date(Date.now() + 5 * 60e3).toISOString(), tries: 0, sent_at: new Date().toISOString() });
      if (!OTPIQ_KEY || testMode) {
        await sb.from("loy_otp_log").insert({ phone, ok: true, info: "test-mode" });
        return J({ ok: true, test_code: code });
      }
      const r = await sendOtpiq(fetch as never, OTPIQ_KEY, phone, code);
      await sb.from("loy_otp_log").insert({ phone, ok: r.ok, info: r.info.slice(0, 380) });
      return r.ok ? J({ ok: true }) : E("تعذر إرسال الرمز، حاول بعد شوية", "send_failed", 502);
    }
    if (path === "/c/login" && req.method === "POST") {
      const phone = normPhone(ascii(str(body.phone, 30)));
      if (!phone) return E("رقم الموبايل غير صحيح", "bad_phone");
      const { data: o } = await sb.from("loy_otps").select("*").eq("phone", phone).maybeSingle();
      if (!o || new Date(o.expires_at).getTime() < Date.now()) return E("الرمز منتهي، اطلب رمز جديد", "expired");
      if (o.tries >= 5) return E("محاولات كثيرة، اطلب رمز جديد", "too_many", 429);
      if ((await sha(`${phone}|${ascii(str(body.code, 20)).replace(/\D/g, "")}|${SRK_TAIL}`)) !== o.code_hash) {
        await sb.from("loy_otps").update({ tries: o.tries + 1 }).eq("phone", phone);
        return E("الرمز غلط", "bad_code");
      }
      let { data: c } = await sb.from("loy_customers").select("*").eq("phone", phone).maybeSingle();
      if (!c) {
        const name = str(body.name, 60);
        if (!name) return E("اكتب اسمك", "need_name");
        ({ data: c } = await sb.from("loy_customers").insert({ phone, name }).select("*").single());
      }
      if (c.blocked) return E("الحساب موقوف، راجع إدارة المول", "blocked", 403);
      await sb.from("loy_otps").delete().eq("phone", phone);
      const t = "c_" + rnd(32);
      await sb.from("loy_sessions").insert({ token_hash: await sha(t), customer_id: c.id, expires_at: new Date(Date.now() + 90 * 864e5).toISOString() });
      return J({ ok: true, token: t, profile: { id: c.id, phone: c.phone, name: c.name } });
    }
    if (path === "/c/posts" && req.method === "GET") {
      const kind = q.get("kind") === "brand" ? "brand" : q.get("kind") === "mall" ? "mall" : undefined;
      return J({ ok: true, items: await postsList({ kind, shop: q.get("shop") || undefined, activeOnly: true }) });
    }
    if (path === "/c/brands" && req.method === "GET") {
      const { data } = await sb.from("loy_brands").select("shop_id,display_name,logo_path").eq("enabled", true);
      const info = await brandsInfo((data || []).map((b) => b.shop_id));
      const urls = await signed((data || []).map((b) => b.logo_path));
      return J({ ok: true, items: (data || []).map((b) => ({ id: b.shop_id, name: info[b.shop_id]?.name || "", logo_url: b.logo_path ? urls[b.logo_path] || null : null }))
        .sort((a, b) => a.name.localeCompare(b.name, "ar")) });
    }

    if (path.startsWith("/c/")) {
      const me = await customerOf(sb, req);
      if (!me) return E("سجّل الدخول", "auth", 401);
      const s = await settings();
      if (path === "/c/me") {
        const pts = await balance(me.id);
        return J({ ok: true, profile: { id: me.id, phone: me.phone, name: me.name }, points: pts, value_iqd: pts * s.point_value_iqd, iqd_per_point: s.iqd_per_point, point_value_iqd: s.point_value_iqd });
      }
      if (path === "/c/receipt" && req.method === "POST") {
        const shopId = str(body.shop_id, 40), amount = int(body.amount), receiptNo = str(body.receipt_no, 40);
        const { data: b } = await sb.from("loy_brands").select("enabled").eq("shop_id", shopId).maybeSingle();
        if (!b?.enabled) return E("اختار البراند", "bad_brand");
        if (!(amount >= s.iqd_per_point) || amount > 100_000_000) return E(`المبلغ لازم يكون ${s.iqd_per_point} دينار أو أكثر`, "bad_amount");
        if (!receiptNo) return E("اكتب رقم الوصل", "no_receipt_no");
        const bytes = decodeImage(body.photo_b64);
        if (!bytes) return E("صوّر الوصل", "no_photo");
        if (isPhotoTooBig(bytes.length)) return E("الصورة كبيرة، الحد 1.5 ميغا", "too_big");
        const { count } = await sb.from("loy_receipts").select("id", { count: "exact", head: true }).eq("customer_id", me.id).gte("created_at", baghdadDayStart());
        if ((count || 0) >= s.daily_receipt_limit) return E(`وصلت الحد اليومي (${s.daily_receipt_limit} وصولات)، جرب باجر`, "daily_limit", 429);
        const photoSha = await sha(bytes);
        const { count: same } = await sb.from("loy_receipts").select("id", { count: "exact", head: true }).eq("photo_sha", photoSha);
        const { data: r, error } = await sb.from("loy_receipts").insert({ customer_id: me.id, shop_id: shopId, amount_claimed: amount, receipt_no: receiptNo, photo_sha: photoSha, flagged: (same || 0) > 0 }).select("id").single();
        if (error) return error.code === "23505" ? E("هذا الوصل مسجّل من قبل", "duplicate", 409) : E("تعذر الحفظ", "db", 500);
        const p = `receipts/${me.id}/${r.id}.jpg`;
        await upload(p, bytes);
        await sb.from("loy_receipts").update({ photo_path: p }).eq("id", r.id);
        return J({ ok: true, id: r.id, status: "pending", expected_points: Math.floor(amount / s.iqd_per_point) });
      }
      if (path === "/c/history") {
        const [{ data: led }, { data: rec }] = await Promise.all([
          sb.from("loy_ledger").select("id,delta,kind,shop_id,amount_iqd,note,at").eq("customer_id", me.id).order("at", { ascending: false }).limit(100),
          sb.from("loy_receipts").select("id,shop_id,amount_claimed,amount_confirmed,receipt_no,status,reason,points,created_at").eq("customer_id", me.id).order("created_at", { ascending: false }).limit(100),
        ]);
        const info = await brandsInfo([...new Set([...(led || []), ...(rec || [])].map((x) => x.shop_id).filter(Boolean))]);
        return J({ ok: true,
          ledger: (led || []).map((l) => ({ ...l, brand: l.shop_id ? info[l.shop_id]?.name || "" : "" })),
          receipts: (rec || []).map((r) => ({ ...r, brand: info[r.shop_id]?.name || "" })) });
      }
      const codeHash = async () => { const d = ascii(str(body.code, 40)).replace(/^MOKPAY:/i, "").replace(/\D/g, ""); return d.length === 10 ? await sha("pay|" + d) : ""; };
      if (path === "/c/pay/preview" && req.method === "POST") {
        const h = await codeHash();
        const { data: c } = h ? await sb.from("loy_pay_codes").select("*").eq("code_hash", h).maybeSingle() : { data: null };
        if (!c) return E("الباركود غير صحيح", "not_found", 404);
        if (c.used_at) return E("هذا الباركود مستخدم", "used", 409);
        if (new Date(c.expires_at).getTime() < Date.now()) return E("انتهت صلاحية الباركود", "expired", 410);
        const pts = await balance(me.id), info = await brandsInfo([c.shop_id]);
        return J({ ok: true, brand: info[c.shop_id]?.name || "", amount_iqd: c.amount_iqd, points: c.points, balance: pts, enough: pts >= c.points, missing: Math.max(0, c.points - pts) });
      }
      if (path === "/c/pay/confirm" && req.method === "POST") {
        const h = await codeHash();
        if (!h) return E("الباركود غير صحيح", "not_found", 404);
        const { data: r } = await sb.rpc("loy_redeem", { p_code_hash: h, p_customer: me.id });
        if (r?.ok) return J({ ok: true, points: r.points, amount_iqd: r.amount, balance: r.balance });
        const m: Record<string, [string, number]> = { not_found: ["الباركود غير صحيح", 404], used: ["هذا الباركود مستخدم", 409], expired: ["انتهت صلاحية الباركود", 410], blocked: ["الحساب موقوف", 403] };
        if (r?.error === "insufficient") return E(`ناقصك ${r.missing} نقطة`, "insufficient", 409, { missing: r.missing });
        const [msg, st] = m[r?.error] || ["تعذر الدفع", 500];
        return E(msg, r?.error || "error", st);
      }
      return E("غير موجود", "not_found", 404);
    }

    // ================= البراند =================
    if (path.startsWith("/b/")) {
      const b = await brandOf(sb, req);
      if (!b) return E("سجّل الدخول بحساب براند مفعّل بالنقاط", "auth", 401);
      if (path === "/b/me") return J({ ok: true, brand: b });
      if (path === "/b/receipts") {
        cleanupPhotos().catch(() => {});
        const st = ["pending", "approved", "rejected"].includes(q.get("status") || "") ? q.get("status")! : "pending";
        const { data } = await sb.from("loy_receipts").select("*").eq("shop_id", b.id).eq("status", st).order("created_at", { ascending: st === "pending" }).limit(100);
        const rows = data || [];
        const { data: cs } = rows.length ? await sb.from("loy_customers").select("id,name,phone").in("id", [...new Set(rows.map((r) => r.customer_id))]) : { data: [] };
        const cm = Object.fromEntries((cs || []).map((c) => [c.id, c]));
        const urls = await signed(rows.map((r) => r.photo_path));
        return J({ ok: true, items: rows.map((r) => ({ id: r.id, customer: cm[r.customer_id]?.name || "", phone: maskPhone(cm[r.customer_id]?.phone || ""), amount_claimed: r.amount_claimed, amount_confirmed: r.amount_confirmed,
          receipt_no: r.receipt_no, photo_url: r.photo_path ? urls[r.photo_path] || null : null, status: r.status, reason: r.reason, points: r.points, flagged: r.flagged, created_at: r.created_at })) });
      }
      if (path === "/b/receipt-decide" && req.method === "POST") {
        const id = str(body.id, 40);
        if (body.action === "approve") {
          const amount = body.amount == null || body.amount === "" ? null : int(body.amount);
          if (amount !== null && !(amount > 0)) return E("المبلغ غير صحيح", "bad_amount");
          const { data: r } = await sb.rpc("loy_approve_receipt", { p_id: id, p_shop: b.id, p_amount: amount, p_by: "brand:" + b.shop });
          if (r?.ok) return J({ ok: true, points: r.points, amount: r.amount });
          const m: Record<string, [string, number]> = { not_found: ["الوصل غير موجود", 404], forbidden: ["هذا الوصل مو لبراندك", 403], decided: ["الوصل منحسم من قبل", 409], duplicate: ["رقم الوصل مقبول من قبل", 409], bad_amount: ["المبلغ غير صحيح", 400] };
          const [msg, st] = m[r?.error] || ["تعذر القبول", 500];
          return E(msg, r?.error || "error", st);
        }
        if (body.action === "reject") {
          const reason = str(body.reason, 200);
          if (!reason) return E("اكتب سبب الرفض", "no_reason");
          const { data: own } = await sb.from("loy_receipts").select("shop_id,status").eq("id", id).maybeSingle();
          if (!own) return E("الوصل غير موجود", "not_found", 404);
          if (own.shop_id !== b.id) return E("هذا الوصل مو لبراندك", "forbidden", 403);
          if (own.status !== "pending") return E("الوصل منحسم من قبل", "decided", 409);
          await sb.from("loy_receipts").update({ status: "rejected", reason, decided_at: new Date().toISOString(), decided_by: "brand:" + b.shop }).eq("id", id).eq("status", "pending");
          return J({ ok: true });
        }
        return E("إجراء غير معروف", "bad_action");
      }
      if (path === "/b/paycode" && req.method === "POST") {
        const amount = int(body.amount_iqd);
        if (!(amount > 0) || amount > 10_000_000) return E("المبلغ غير صحيح", "bad_amount");
        const s = await settings();
        const pts = pointsToSpend(amount, s.point_value_iqd);
        const n = new Uint32Array(2); crypto.getRandomValues(n);
        const digits = (String(n[0] % 100000).padStart(5, "0") + String(n[1] % 100000).padStart(5, "0"));
        const exp = new Date(Date.now() + 5 * 60e3).toISOString();
        const { data, error } = await sb.from("loy_pay_codes").insert({ code_hash: await sha("pay|" + digits), shop_id: b.id, amount_iqd: amount, points: pts, expires_at: exp }).select("id").single();
        if (error) return E("حاول مرة ثانية", "retry", 503);
        return J({ ok: true, id: data.id, code: "MOKPAY:" + digits, digits, points: pts, amount_iqd: amount, expires_at: exp });
      }
      if (path === "/b/paycode" && req.method === "GET") {
        const { data: c } = await sb.from("loy_pay_codes").select("*").eq("id", q.get("id") || "").eq("shop_id", b.id).maybeSingle();
        if (!c) return E("غير موجود", "not_found", 404);
        if (c.used_at) {
          const { data: cu } = await sb.from("loy_customers").select("name").eq("id", c.customer_id).maybeSingle();
          return J({ ok: true, status: "paid", customer_name: cu?.name || "", amount_iqd: c.amount_iqd, points: c.points });
        }
        return J({ ok: true, status: new Date(c.expires_at).getTime() < Date.now() ? "expired" : "waiting", expires_at: c.expires_at });
      }
      if (path === "/b/posts") {
        if (req.method === "POST") return await savePost(body, "brand", b.id);
        return J({ ok: true, items: await postsList({ kind: "brand", shop: b.id, activeOnly: false }) });
      }
      if (path === "/b/report") return J({ ok: true, ...(await report(b.id, q.get("from"), q.get("to"))) });
      return E("غير موجود", "not_found", 404);
    }

    // ================= المدير =================
    if (path.startsWith("/m/")) {
      if (!(await isManager(sb, req))) return E("سجّل الدخول كمدير", "auth", 401);
      if (path === "/m/settings") {
        if (req.method === "POST") {
          const patch: Record<string, unknown> = { updated_at: new Date().toISOString() };
          for (const k of ["iqd_per_point", "point_value_iqd", "daily_receipt_limit", "photo_days"]) if (body[k] != null) {
            const v = int(body[k]); if (!(v > 0)) return E("قيمة غير صحيحة: " + k, "bad_value"); patch[k] = v;
          }
          if (body.points_expire != null) patch.points_expire = !!body.points_expire;
          if (body.test_otp != null) patch.test_otp = !!body.test_otp;
          await sb.from("loy_settings").update(patch).eq("id", 1);
        }
        return J({ ok: true, settings: await settings() });
      }
      if (path === "/m/customers") {
        const term = str(q.get("q"), 40).replace(/[%,()]/g, "");
        let qq = sb.from("loy_customers").select("*").order("created_at", { ascending: false }).limit(100);
        if (term) qq = qq.or(`phone.ilike.%${term}%,name.ilike.%${term}%`);
        const { data } = await qq;
        const ids = (data || []).map((c) => c.id);
        const { data: bal } = ids.length ? await sb.from("loy_balances").select("*").in("customer_id", ids) : { data: [] };
        const bm = Object.fromEntries((bal || []).map((x) => [x.customer_id, x.points]));
        return J({ ok: true, items: (data || []).map((c) => ({ ...c, points: bm[c.id] || 0 })) });
      }
      if (path === "/m/customer-block" && req.method === "POST") {
        await sb.from("loy_customers").update({ blocked: !!body.blocked }).eq("id", str(body.id, 40));
        if (body.blocked) await sb.from("loy_sessions").delete().eq("customer_id", str(body.id, 40));
        return J({ ok: true });
      }
      if (path === "/m/adjust" && req.method === "POST") {
        const delta = int(body.delta), note = str(body.note, 200);
        if (!delta) return E("اكتب عدد النقاط", "bad_delta");
        if (!note) return E("اكتب السبب", "no_note");
        const { data: r } = await sb.rpc("loy_adjust", { p_customer: str(body.customer_id, 40), p_delta: delta, p_note: note, p_by: "manager" });
        return r?.ok ? J({ ok: true, balance: r.balance }) : E(r?.error === "negative" ? `الرصيد ما يكفي (${r.balance})` : "تعذر التصحيح", r?.error || "error");
      }
      if (path === "/m/receipts") {
        cleanupPhotos().catch(() => {});
        let qq = sb.from("loy_receipts").select("*").order("created_at", { ascending: false }).limit(200);
        if (["pending", "approved", "rejected"].includes(q.get("status") || "")) qq = qq.eq("status", q.get("status")!);
        if (q.get("flagged") === "1") qq = qq.eq("flagged", true);
        if (q.get("shop")) qq = qq.eq("shop_id", q.get("shop")!);
        const { data } = await qq;
        const rows = data || [];
        const info = await brandsInfo([...new Set(rows.map((r) => r.shop_id))]);
        const { data: cs } = rows.length ? await sb.from("loy_customers").select("id,name,phone").in("id", [...new Set(rows.map((r) => r.customer_id))]) : { data: [] };
        const cm = Object.fromEntries((cs || []).map((c) => [c.id, c]));
        const urls = await signed(rows.map((r) => r.photo_path));
        return J({ ok: true, items: rows.map((r) => ({ ...r, brand: info[r.shop_id]?.name || "", customer: cm[r.customer_id]?.name || "", phone: cm[r.customer_id]?.phone || "", photo_url: r.photo_path ? urls[r.photo_path] || null : null })) });
      }
      if (path === "/m/brands") {
        if (req.method === "POST") {
          const shopId = str(body.shop_id, 40);
          const { data: g } = await sb.from("gate_shops").select("id,status").eq("id", shopId).maybeSingle();
          if (!g || g.status !== "approved") return E("المحل غير مقبول بالمسواك", "not_approved");
          const row: Record<string, unknown> = { shop_id: shopId };
          if (body.enabled != null) row.enabled = !!body.enabled;
          if (body.display_name != null) row.display_name = str(body.display_name, 80);
          if (body.logo_b64) {
            const bytes = decodeImage(body.logo_b64);
            if (!bytes || isPhotoTooBig(bytes.length)) return E("الشعار غير صالح أو كبير", "bad_image");
            row.logo_path = `logos/${shopId}.jpg`;
            await upload(row.logo_path as string, bytes);
          }
          await sb.from("loy_brands").upsert(row);
          return J({ ok: true });
        }
        const [{ data: g }, { data: lb }] = await Promise.all([
          sb.from("gate_shops").select("id,shop,name,phone,sec").eq("status", "approved").order("shop"),
          sb.from("loy_brands").select("*"),
        ]);
        const lm = Object.fromEntries((lb || []).map((x) => [x.shop_id, x]));
        const urls = await signed((lb || []).map((x) => x.logo_path));
        return J({ ok: true, items: (g || []).map((s) => ({ shop_id: s.id, shop: s.shop, owner: s.name, phone: s.phone, sec: s.sec,
          enabled: !!lm[s.id]?.enabled, display_name: lm[s.id]?.display_name || "", logo_url: lm[s.id]?.logo_path ? urls[lm[s.id].logo_path] || null : null })) });
      }
      if (path === "/m/posts") {
        if (req.method === "POST") return await savePost(body, "mall", null);
        return J({ ok: true, items: await postsList({ kind: q.get("kind") || undefined, activeOnly: false }) });
      }
      if (path === "/m/settlement") {
        const r = await report(null, q.get("from"), q.get("to"));
        if (q.get("format") === "csv") {
          const lines = ["البراند,وصولات مقبولة,نقاط ممنوحة,نقاط مصروفة,المستحق بالدينار", ...r.brands.map((x: any) => [x.brand, x.receipts, x.points_given, x.points_spent, x.due_iqd].join(","))];
          return new Response("\ufeff" + lines.join("\n"), { headers: { ...CORS, "content-type": "text/csv; charset=utf-8", "content-disposition": "attachment; filename=settlement.csv" } });
        }
        return J({ ok: true, ...r });
      }
      return E("غير موجود", "not_found", 404);
    }
    return E("غير موجود", "not_found", 404);
  } catch (e) {
    console.log(JSON.stringify({ loyalty_error: String((e as Error)?.message || e).slice(0, 300) }));
    return E("خطأ بالسيرفر", "server", 500);
  }
});

// تقرير لبراند واحد أو لكل البراندات: الوصولات المقبولة، النقاط الممنوحة والمصروفة، والمستحق على المول.
async function report(shopId: string | null, from: string | null, to: string | null) {
  const f = from && !isNaN(Date.parse(from)) ? new Date(from).toISOString() : new Date(Date.now() - 30 * 864e5).toISOString();
  const t = to && !isNaN(Date.parse(to)) ? new Date(Date.parse(to) + 864e5).toISOString() : new Date(Date.now() + 864e5).toISOString();
  let lq = sb.from("loy_ledger").select("shop_id,kind,delta,amount_iqd").in("kind", ["earn", "spend"]).gte("at", f).lt("at", t).limit(50000);
  if (shopId) lq = lq.eq("shop_id", shopId);
  const { data } = await lq;
  const agg: Record<string, { receipts: number; points_given: number; points_spent: number; due_iqd: number; sales_iqd: number }> = {};
  for (const r of data || []) {
    if (!r.shop_id) continue;
    const a = (agg[r.shop_id] ||= { receipts: 0, points_given: 0, points_spent: 0, due_iqd: 0, sales_iqd: 0 });
    if (r.kind === "earn") { a.receipts++; a.points_given += r.delta; a.sales_iqd += r.amount_iqd || 0; }
    else { a.points_spent += -r.delta; a.due_iqd += r.amount_iqd || 0; }
  }
  const info = await brandsInfo(Object.keys(agg));
  const brands = Object.entries(agg).map(([id, a]) => ({ shop_id: id, brand: info[id]?.name || "", ...a })).sort((x, y) => y.due_iqd - x.due_iqd);
  const total = brands.reduce((s, b) => ({ points_given: s.points_given + b.points_given, points_spent: s.points_spent + b.points_spent, due_iqd: s.due_iqd + b.due_iqd }), { points_given: 0, points_spent: 0, due_iqd: 0 });
  return { from: f, to: t, brands, total };
}
