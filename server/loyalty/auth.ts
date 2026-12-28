// الهويات الثلاث: الزبون (c_)، البراند (s_ من المسواك)، المدير (m_ من المسواك).
import type { SupabaseClient } from "npm:@supabase/supabase-js@2";

const enc = new TextEncoder();
export const hex = (b: ArrayBuffer | Uint8Array) => [...new Uint8Array(b as ArrayBuffer)].map((x) => x.toString(16).padStart(2, "0")).join("");
export const sha = async (s: string | Uint8Array) => hex(await crypto.subtle.digest("SHA-256", typeof s === "string" ? enc.encode(s) : s));
export const rnd = (n: number) => hex(crypto.getRandomValues(new Uint8Array(n)));
export const bearer = (req: Request) => (req.headers.get("authorization") || "").replace(/^Bearer\s+/i, "").trim();

export type Customer = { id: string; phone: string; name: string; blocked: boolean };
export type Brand = { id: string; shop: string; name: string; display_name: string };

export async function customerOf(sb: SupabaseClient, req: Request): Promise<Customer | null> {
  const t = bearer(req);
  if (!t.startsWith("c_")) return null;
  const { data: s } = await sb.from("loy_sessions").select("customer_id,expires_at").eq("token_hash", await sha(t)).maybeSingle();
  if (!s || new Date(s.expires_at).getTime() < Date.now()) return null;
  const { data: c } = await sb.from("loy_customers").select("id,phone,name,blocked").eq("id", s.customer_id).maybeSingle();
  return c && !c.blocked ? (c as Customer) : null;
}

export async function brandOf(sb: SupabaseClient, req: Request): Promise<Brand | null> {
  const t = bearer(req);
  if (!t.startsWith("s_")) return null;
  const { data: s } = await sb.from("gate_shop_sessions").select("shop_id,expires_at").eq("token_hash", await sha(t)).maybeSingle();
  if (!s || new Date(s.expires_at).getTime() < Date.now()) return null;
  const { data: g } = await sb.from("gate_shops").select("id,shop,name,status").eq("id", s.shop_id).maybeSingle();
  if (!g || g.status !== "approved") return null;
  const { data: b } = await sb.from("loy_brands").select("enabled,display_name").eq("shop_id", g.id).maybeSingle();
  if (!b || !b.enabled) return null;
  return { id: g.id, shop: g.shop, name: g.name, display_name: b.display_name || g.shop };
}

export async function isManager(sb: SupabaseClient, req: Request): Promise<boolean> {
  const t = bearer(req);
  if (!t.startsWith("m_")) return false;
  const { data } = await sb.from("manager_sessions").select("expires_at").eq("token_hash", await sha(t)).maybeSingle();
  return !!data && new Date(data.expires_at).getTime() > Date.now();
}
