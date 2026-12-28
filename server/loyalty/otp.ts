// إرسال رمز التحقق عن طريق OTPIQ (واتساب أولاً ثم SMS). الدالة صافية: الطالب يمرر fetch.
export type Fetch = (url: string, init: { method: string; headers: Record<string, string>; body: string }) =>
  Promise<{ ok: boolean; status: number; text(): Promise<string> }>;

export async function sendOtpiq(f: Fetch, key: string, phone07: string, code: string): Promise<{ ok: boolean; info: string }> {
  const hide = (s: string) => (key ? s.split(key).join("***") : s);
  try {
    const r = await f("https://api.otpiq.com/api/sms", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${key}` },
      body: JSON.stringify({ phoneNumber: "964" + phone07.slice(1), smsType: "verification", verificationCode: code, provider: "whatsapp-sms" }),
    });
    return { ok: r.ok, info: hide(`otpiq ${r.status} ${(await r.text()).slice(0, 300)}`) };
  } catch (e) {
    return { ok: false, info: hide("otpiq error " + String(e).slice(0, 200)) };
  }
}
