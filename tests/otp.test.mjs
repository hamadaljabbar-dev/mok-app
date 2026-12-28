import { test } from "node:test";
import assert from "node:assert/strict";
import { sendOtpiq } from "../server/loyalty/otp.ts";

const fake = (status, body = "{}") => {
  const calls = [];
  const f = async (u, i) => { calls.push({ u, i }); return { ok: status < 300, status, text: async () => body }; };
  f.calls = calls; return f;
};
test("OTPIQ payload uses 964 number and verification type", async () => {
  const f = fake(200, '{"smsId":"x"}');
  const r = await sendOtpiq(f, "SECRETKEY", "07701234567", "123456");
  assert.equal(r.ok, true);
  const b = JSON.parse(f.calls[0].i.body);
  assert.equal(f.calls[0].u, "https://api.otpiq.com/api/sms");
  assert.equal(b.phoneNumber, "9647701234567");
  assert.equal(b.smsType, "verification");
  assert.equal(b.verificationCode, "123456");
  assert.equal(b.provider, "whatsapp-sms");
  assert.equal(f.calls[0].i.headers.Authorization, "Bearer SECRETKEY");
});
test("key never appears in info; failure reported", async () => {
  const r = await sendOtpiq(fake(401, "bad key SECRETKEY"), "SECRETKEY", "07701234567", "1");
  assert.equal(r.ok, false);
  assert.ok(!r.info.includes("SECRETKEY"));
});
test("network error is caught", async () => {
  const r = await sendOtpiq(async () => { throw new Error("down"); }, "K", "07701234567", "1");
  assert.equal(r.ok, false);
  assert.match(r.info, /down/);
});
