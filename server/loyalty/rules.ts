// قواعد النقاط: دوال صافية بدون شبكة، تستعملها دالة السيرفر وتنفحص بالاختبارات.

/** النقاط المكتسبة من مبلغ وصل مؤكد: نقطة لكل iqdPerPoint دينار (تقريب لتحت). */
export function pointsEarned(amountIqd: number, iqdPerPoint: number): number {
  if (!(iqdPerPoint > 0)) throw new Error("iqdPerPoint must be > 0");
  if (!(amountIqd > 0)) return 0;
  return Math.floor(amountIqd / iqdPerPoint);
}

/** النقاط اللي تنخصم لدفع مبلغ: كل نقطة تسوى pointValueIqd دينار (تقريب لفوك). */
export function pointsToSpend(amountIqd: number, pointValueIqd: number): number {
  if (!(pointValueIqd > 0)) throw new Error("pointValueIqd must be > 0");
  if (!(amountIqd > 0) || !Number.isInteger(amountIqd)) throw new Error("amount must be a positive integer");
  return Math.ceil(amountIqd / pointValueIqd);
}

/** يوحّد رقم الموبايل العراقي إلى 07XXXXXXXXX، أو null إذا غلط. */
export function normPhone(p: string): string | null {
  let d = String(p ?? "").replace(/\D/g, "");
  if (d.startsWith("00964")) d = d.slice(5);
  else if (d.startsWith("964")) d = d.slice(3);
  if (d.startsWith("7") && d.length === 10) d = "0" + d;
  return /^07[3-9]\d{8}$/.test(d) ? d : null;
}

export const MAX_PHOTO_BYTES = 1_500_000;
export function isPhotoTooBig(bytes: number): boolean {
  return bytes > MAX_PHOTO_BYTES;
}
