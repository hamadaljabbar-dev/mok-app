import { test } from "node:test";
import assert from "node:assert/strict";
import { pointsEarned, pointsToSpend, normPhone, isPhotoTooBig } from "../server/loyalty/rules.ts";

test("pointsEarned floors per 1000", () => {
  assert.equal(pointsEarned(999, 1000), 0);
  assert.equal(pointsEarned(25500, 1000), 25);
});
test("pointsToSpend rounds up per 50", () => {
  assert.equal(pointsToSpend(50, 50), 1);
  assert.equal(pointsToSpend(51, 50), 2);
  assert.throws(() => pointsToSpend(0, 50));
});
test("normPhone", () => {
  assert.equal(normPhone("+964 770 123 4567"), "07701234567");
  assert.equal(normPhone("9647701234567"), "07701234567");
  assert.equal(normPhone("07701234567"), "07701234567");
  assert.equal(normPhone("0612"), null);
});
test("isPhotoTooBig at 1.5MB", () => {
  assert.equal(isPhotoTooBig(1_500_000), false);
  assert.equal(isPhotoTooBig(1_500_001), true);
});
