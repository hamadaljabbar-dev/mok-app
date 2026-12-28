# Mall of Kirkuk Points — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A loyalty + offers system for Mall of Kirkuk: customer app, brand app (MOK Partners), and admin pages in the Masawak dashboard, all on the Masawak Supabase project.

**Architecture:** New tables (prefix `loy_`) and a new edge function `loyalty` in Supabase project `umfwnutgudjoayvarhpo`, reusing Masawak's brand accounts (`gate_shops`, `s_` tokens) and manager sessions (`m_` tokens). Point balances are the sum of an append-only ledger; redemption and receipt approval run in SQL functions with row locks. Two Flutter apps share one package in one repo; GitHub Actions builds APKs.

**Tech Stack:** Supabase (Postgres 17, Deno edge functions, Storage), Flutter (stable), Dart `http`, `mobile_scanner`, `qr_flutter`, `image_picker`, OTPIQ for OTP, GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-28-mall-points-design.md`.

## Global Constraints

- Earn: `points = floor(confirmed_amount_iqd / 1000)`. Spend: `points = ceil(amount_iqd / 50)`. Both values live in `loy_settings` and are editable from the dashboard.
- Max **5** receipts per customer per day (setting). Receipt photos deleted after **90** days, rows kept.
- A receipt is accepted once: unique `(shop_id, receipt_no)` among non-rejected receipts; identical photo hash → `flagged = true`.
- Pay code: random, valid **5 minutes**, single use, customer must confirm; balance can never go negative.
- Ledger rows are never updated or deleted.
- Customer login: phone `07xxxxxxxxx` + 6-digit OTP via OTPIQ (`OTPIQ_API_KEY` secret, entered by the user), OTP valid 5 min, max 5 sends/hour/phone, 60 s resend cooldown, 5 wrong tries.
- Brand login: existing `POST /api/g/login` (Masawak), only `gate_shops.status = 'approved'` AND `loy_brands.enabled`.
- UI: Arabic, RTL, font Alexandria. App names: «مول أوف كركوك» (customer), «MOK Partners» (brand).
- All `loy_` tables: RLS on, no policies (edge function uses service role only). Storage bucket `loyalty`, private; images served by signed URLs (1 h).

## Review Focus

1. Same pay code scanned twice / by two customers at once → only one succeeds (Task 2 test `redeem_twice`).
2. Customer with too few points scans a code → clear "ناقصك N نقطة", no ledger row (Task 2 `redeem_insufficient`).
3. Brand approves a receipt whose number another approved receipt already uses → rejected with message, no points (Task 2 `approve_duplicate_no`).
4. Expired code (>5 min) → "انتهت صلاحية الباركود" (Task 2 `redeem_expired`).
5. Brand acting on another brand's receipt or code → 403 (Task 3 `brand_scope`).

---

### Task 1: Repo, spec, and pure rules

**Files:**
- Create: `docs/design.md` (copy of the spec), `server/loyalty/rules.ts`, `tests/rules.test.mjs`, `scripts/test.sh`

**Interfaces:**
- Produces: `pointsEarned(amountIqd: number, iqdPerPoint: number): number`, `pointsToSpend(amountIqd: number, pointValueIqd: number): number`, `normPhone(p: string): string | null` (accepts `07…`, `+9647…`, `9647…` → `07XXXXXXXXX` or null), `isPhotoTooBig(bytes: number): boolean` (> 1.5 MB).

- [ ] **Step 1: Tests** — `pointsEarned(999,1000)==0`, `pointsEarned(25500,1000)==25`, `pointsToSpend(50,50)==1`, `pointsToSpend(51,50)==2`, `pointsToSpend(0,50)` throws, `normPhone('+964 770 123 4567')=='07701234567'`, `normPhone('0612')==null`.
- [ ] **Step 2:** `bash scripts/test.sh` (runs `node --experimental-strip-types --test tests/`) → FAIL.
- [ ] **Step 3:** Implement `rules.ts`.
- [ ] **Step 4:** tests PASS.
- [ ] **Step 5:** Commit `rules + spec`.

### Task 2: Database

**Files:**
- Create: `server/migrations/001_loyalty.sql`, `tests/sql/loyalty_checks.sql`

**Interfaces:**
- Produces tables: `loy_settings(id int pk default 1, iqd_per_point int 1000, point_value_iqd int 50, daily_receipt_limit int 5, photo_days int 90, points_expire bool false)`; `loy_customers(id uuid pk, phone text unique, name text, blocked bool, created_at)`; `loy_sessions(token_hash pk, customer_id, expires_at)`; `loy_otps(phone pk, code_hash, expires_at, tries int, sent_at)`; `loy_otp_log(id bigserial, phone, ok bool, info text, at)`; `loy_brands(shop_id uuid pk → gate_shops.id, enabled bool, display_name, logo_path)`; `loy_receipts(id uuid pk, customer_id, shop_id, amount_claimed int, amount_confirmed int, receipt_no text, photo_path, photo_sha text, status text check in ('pending','approved','rejected'), reason, points int, flagged bool, created_at, decided_at, decided_by)`; `loy_ledger(id bigserial, customer_id, delta int, kind text check in ('earn','spend','adjust'), ref text, note, by text, at)`; `loy_pay_codes(id uuid pk, code_hash text unique, shop_id, amount_iqd int, points int, expires_at, used_at, customer_id)`; `loy_posts(id uuid pk, kind text check in ('mall','brand'), shop_id null, title, body, image_path, ends_at, created_at, deleted bool)`.
- Partial unique index `loy_receipts(shop_id, receipt_no) where status <> 'rejected'`.
- Trigger `loy_ledger_immutable` raising on UPDATE/DELETE.
- View `loy_balances(customer_id, points)`.
- SQL functions (all `security definer`, return jsonb `{ok, error?, ...}`):
  - `loy_approve_receipt(p_id uuid, p_shop uuid, p_amount int, p_by text)` — locks receipt, checks shop and pending, computes points from settings, sets approved, inserts `earn` ledger row with `ref = receipt id`.
  - `loy_redeem(p_code_hash text, p_customer uuid)` — locks code row `FOR UPDATE`, checks unused + not expired, locks customer, checks balance ≥ points, inserts `spend` row, sets `used_at`, `customer_id`.
  - `loy_adjust(p_customer uuid, p_delta int, p_note text, p_by text)` — rejects if result < 0.

- [ ] **Step 1: Checks** in `tests/sql/loyalty_checks.sql`, each in a transaction rolled back: `redeem_twice` (second call `{ok:false,error:'used'}`), `redeem_insufficient` (`error:'insufficient', missing:N`), `redeem_expired` (`error:'expired'`), `approve_duplicate_no` (second approval with same receipt_no fails `error:'duplicate'`), `approve_points` (25,500 → 25 points, balance 25), `ledger_immutable` (UPDATE raises).
- [ ] **Step 2:** Apply migration on Supabase (`apply_migration` name `loyalty_001`), run checks with `execute_sql` → all report expected values. Create bucket `loyalty` (private).
- [ ] **Step 3:** Commit.

### Task 3: Edge function `loyalty`

**Files:**
- Create: `server/loyalty/index.ts` (router), `server/loyalty/auth.ts`, `server/loyalty/otp.ts`, `server/loyalty/rules.ts` (from Task 1), `tests/otp.test.mjs`

**Interfaces:**
- Consumes: Task 1 functions, Task 2 SQL functions.
- Produces HTTP API at `https://umfwnutgudjoayvarhpo.supabase.co/functions/v1/loyalty` (JSON, `Authorization: Bearer <token>`, errors `{error:"<Arabic message>", code}`):
  - Customer (`c_` tokens, 90-day sessions): `POST /c/otp {phone}`, `POST /c/login {phone, code, name?}` → `{token, profile}`, `GET /c/me` → `{profile, points, value_iqd}`, `GET /c/brands`, `POST /c/receipt {shop_id, amount, receipt_no, photo_b64}`, `GET /c/history`, `POST /c/pay/preview {code}` → `{brand, amount_iqd, points, enough, missing}`, `POST /c/pay/confirm {code}`, `GET /c/posts?kind=mall|brand&shop=`.
  - Brand (Masawak `s_` tokens): `GET /b/receipts?status=`, `POST /b/receipt-decide {id, action:'approve'|'reject', amount?, reason?}`, `POST /b/paycode {amount_iqd}` → `{id, code, expires_at}`, `GET /b/paycode?id=` → `{status:'waiting'|'paid'|'expired', customer_name?}`, `GET/POST /b/posts`, `GET /b/report?from=&to=`.
  - Manager (Masawak `m_` tokens): `GET/POST /m/settings`, `GET /m/customers?q=`, `POST /m/adjust`, `GET /m/receipts?status=&flagged=`, `GET/POST /m/brands`, `GET/POST /m/posts`, `GET /m/settlement?from=&to=&format=json|csv`.
- `otp.ts`: `sendOtpiq(fetch, key, phone07, code): Promise<{ok, info}>` (same request shape as Ejari: `phoneNumber: 964…`, `smsType: 'verification'`, `provider: 'whatsapp-sms'`).
- Pay code format: 10 random digits shown as QR payload `MOKPAY:<digits>`; stored as sha256.
- Photo: decoded JPEG ≤ 1.5 MB, stored `receipts/<customer>/<id>.jpg`, `photo_sha` = sha256 of bytes; same sha on another receipt → `flagged`.
- Daily cron (pg_cron, 03:00) deletes photos older than `photo_days` and nulls `photo_path`.

- [ ] **Step 1: Tests** (`tests/otp.test.mjs`, fake fetch): OTPIQ payload uses `9647…`, key never in `info`.
- [ ] **Step 2:** FAIL → implement `otp.ts` → PASS.
- [ ] **Step 3:** Implement `auth.ts` (`customerOf`, `brandOf` requiring approved + `loy_brands.enabled`, `isManager`) and router.
- [ ] **Step 4:** Deploy (`verify_jwt: false`), then live checks from a browser tab (`fetch`), cleaning test rows after: login with OTP in test mode (no `OTPIQ_API_KEY` → code returned in response only when secret `LOY_TEST=1`), submit receipt, approve as brand, create paycode, preview + confirm as customer, `brand_scope` (other brand's receipt id → 403), settlement shows the spend.
- [ ] **Step 5:** Remove `LOY_TEST`, commit.

### Task 4: Dashboard pages in Masawak

**Files:** Masawak manager dashboard source (fetch the live deploy of site `masawak-manager-iq` from Netlify; if the source cannot be fetched, create `admin/points.html` in this repo with the dashboard's CSS and deploy it next to it as `/points.html`).

**Interfaces:** Consumes Task 3 `/m/*` endpoints with the dashboard's existing manager token.

- [ ] **Step 1:** New sidebar section «النقاط» with tabs: الإعدادات، الزبائن (search, balance, adjust with reason)، الوصولات (filters, flagged badge, photo preview)، البراندات (enable, name, logo)، الحملات (create/edit/delete mall posts with image + end date)، التسوية (date range, per-brand points and IQD, Excel export).
- [ ] **Step 2:** Manual check in browser against live API with test data; clean up.
- [ ] **Step 3:** Deploy, commit.

### Task 5: Flutter shared package + customer app

**Files:**
- Create: `apps/shared/` (`api.dart` client, `theme.dart` RTL + Alexandria, `widgets/`), `apps/customer/` (screens: login, home, add_receipt, pay_scan, pay_confirm, posts, offers, history), tests in `apps/shared/test/` and `apps/customer/test/`.

**Interfaces:**
- Consumes: Task 3 `/c/*`.
- Produces: `LoyaltyApi(baseUrl, tokenStore)` with one method per endpoint returning typed models (`Profile`, `Brand`, `Receipt`, `PayPreview`, `Post`, `LedgerEntry`); errors as `ApiError(code, message)`.

- [ ] **Step 1: Tests:** `LoyaltyApi` parses each response (fake `http.Client`); `ApiError` carries Arabic message; pay preview shows «ناقصك 3 نقطة» when `enough=false`; receipt form blocks amount < 1000 and empty receipt number.
- [ ] **Step 2:** FAIL → implement → `flutter test` PASS.
- [ ] **Step 3:** Commit.

### Task 6: Brand app (MOK Partners)

**Files:** `apps/brand/` (screens: login, receipts list + decide, paycode (amount → QR, polls `/b/paycode` every 2 s until paid/expired), my_offers, report), tests in `apps/brand/test/`.

**Interfaces:** Consumes Task 3 `/b/*` and Masawak `POST /api/g/login`, reuses `apps/shared`.

- [ ] **Step 1: Tests:** paycode screen shows «تم الدفع — <name>» on `paid`, «انتهت الصلاحية» on `expired`; approve dialog sends edited amount; reject requires a reason.
- [ ] **Step 2:** FAIL → implement → PASS. Commit.

### Task 7: CI and APKs

**Files:** `.github/workflows/apps.yml`

- [ ] **Step 1:** Workflow: `flutter test` for shared, customer, brand; `node --test` for server tests; build release APKs for both apps; upload artifacts.
- [ ] **Step 2:** Push, run passes, send APK links to the user.

## Out of plan (user steps)
- Enter `OTPIQ_API_KEY` in the Masawak Supabase project's edge function secrets.
- Mall logo for app icons.
- Google Play listings + closed tests (12 testers × 14 days per app); Apple after the developer account is approved.
