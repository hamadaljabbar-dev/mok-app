-- برنامج نقاط مول أوف كركوك. كل الجداول تبدي بـ loy_ وما إلها سياسات RLS:
-- الوصول بس من دالة السيرفر loyalty بمفتاح الخدمة.

create table if not exists loy_settings (
  id int primary key default 1 check (id = 1),
  iqd_per_point int not null default 1000 check (iqd_per_point > 0),
  point_value_iqd int not null default 50 check (point_value_iqd > 0),
  daily_receipt_limit int not null default 5 check (daily_receipt_limit > 0),
  photo_days int not null default 90 check (photo_days > 0),
  points_expire boolean not null default false,
  updated_at timestamptz not null default now()
);
insert into loy_settings (id) values (1) on conflict do nothing;

create table if not exists loy_customers (
  id uuid primary key default gen_random_uuid(),
  phone text not null unique,
  name text not null default '',
  blocked boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists loy_sessions (
  token_hash text primary key,
  customer_id uuid not null references loy_customers(id) on delete cascade,
  expires_at timestamptz not null
);

create table if not exists loy_otps (
  phone text primary key,
  code_hash text not null,
  expires_at timestamptz not null,
  tries int not null default 0,
  sent_at timestamptz not null default now()
);

create table if not exists loy_otp_log (
  id bigserial primary key,
  phone text not null,
  ok boolean not null,
  info text,
  at timestamptz not null default now()
);
create index if not exists loy_otp_log_phone_at on loy_otp_log (phone, at desc);

create table if not exists loy_brands (
  shop_id uuid primary key references gate_shops(id) on delete cascade,
  enabled boolean not null default false,
  display_name text not null default '',
  logo_path text
);

create table if not exists loy_receipts (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references loy_customers(id) on delete cascade,
  shop_id uuid not null references gate_shops(id) on delete cascade,
  amount_claimed int not null check (amount_claimed > 0),
  amount_confirmed int,
  receipt_no text not null,
  photo_path text,
  photo_sha text,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  reason text,
  points int,
  flagged boolean not null default false,
  created_at timestamptz not null default now(),
  decided_at timestamptz,
  decided_by text
);
create unique index if not exists loy_receipts_no_once on loy_receipts (shop_id, lower(receipt_no)) where status <> 'rejected';
create index if not exists loy_receipts_shop_status on loy_receipts (shop_id, status, created_at desc);
create index if not exists loy_receipts_customer on loy_receipts (customer_id, created_at desc);
create index if not exists loy_receipts_sha on loy_receipts (photo_sha);

create table if not exists loy_ledger (
  id bigserial primary key,
  customer_id uuid not null references loy_customers(id),
  delta int not null check (delta <> 0),
  kind text not null check (kind in ('earn','spend','adjust')),
  ref text,
  shop_id uuid,
  amount_iqd int,
  note text,
  by text,
  at timestamptz not null default now()
);
create index if not exists loy_ledger_customer on loy_ledger (customer_id, at desc);
create index if not exists loy_ledger_shop on loy_ledger (shop_id, kind, at);

create or replace function loy_ledger_immutable() returns trigger language plpgsql as $$
begin raise exception 'loy_ledger is append-only'; end $$;
drop trigger if exists loy_ledger_no_change on loy_ledger;
create trigger loy_ledger_no_change before update or delete on loy_ledger
  for each row execute function loy_ledger_immutable();

create or replace view loy_balances as
  select c.id as customer_id, coalesce(sum(l.delta), 0)::int as points
  from loy_customers c left join loy_ledger l on l.customer_id = c.id
  group by c.id;

create table if not exists loy_pay_codes (
  id uuid primary key default gen_random_uuid(),
  code_hash text not null unique,
  shop_id uuid not null references gate_shops(id) on delete cascade,
  amount_iqd int not null check (amount_iqd > 0),
  points int not null check (points > 0),
  expires_at timestamptz not null,
  used_at timestamptz,
  customer_id uuid references loy_customers(id),
  created_at timestamptz not null default now()
);

create table if not exists loy_posts (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('mall','brand')),
  shop_id uuid references gate_shops(id) on delete cascade,
  title text not null,
  body text not null default '',
  image_path text,
  ends_at timestamptz,
  created_at timestamptz not null default now(),
  deleted boolean not null default false,
  check ((kind = 'mall') = (shop_id is null))
);
create index if not exists loy_posts_list on loy_posts (kind, deleted, created_at desc);

do $$ declare t text; begin
  foreach t in array array['loy_settings','loy_customers','loy_sessions','loy_otps','loy_otp_log','loy_brands','loy_receipts','loy_ledger','loy_pay_codes','loy_posts'] loop
    execute format('alter table %I enable row level security', t);
  end loop;
end $$;

-- قبول وصل: يقفل الوصل، يتأكد إنه لنفس البراند وبعده قيد المراجعة، يحسب النقاط ويسجلها.
create or replace function loy_approve_receipt(p_id uuid, p_shop uuid, p_amount int, p_by text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare r loy_receipts; s loy_settings; amt int; pts int;
begin
  select * into r from loy_receipts where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'not_found'); end if;
  if r.shop_id <> p_shop then return jsonb_build_object('ok', false, 'error', 'forbidden'); end if;
  if r.status <> 'pending' then return jsonb_build_object('ok', false, 'error', 'decided'); end if;
  amt := coalesce(p_amount, r.amount_claimed);
  if amt is null or amt <= 0 then return jsonb_build_object('ok', false, 'error', 'bad_amount'); end if;
  if exists (select 1 from loy_receipts where shop_id = r.shop_id and lower(receipt_no) = lower(r.receipt_no)
             and status = 'approved' and id <> r.id) then
    return jsonb_build_object('ok', false, 'error', 'duplicate');
  end if;
  select * into s from loy_settings where id = 1;
  pts := floor(amt::numeric / s.iqd_per_point)::int;
  update loy_receipts set status = 'approved', amount_confirmed = amt, points = pts,
    decided_at = now(), decided_by = p_by where id = r.id;
  if pts > 0 then
    insert into loy_ledger (customer_id, delta, kind, ref, shop_id, amount_iqd, by)
      values (r.customer_id, pts, 'earn', r.id::text, r.shop_id, amt, p_by);
  end if;
  return jsonb_build_object('ok', true, 'points', pts, 'amount', amt);
end $$;

-- الدفع بالنقاط: يقفل الباركود ثم الزبون، ويمنع الاستخدام المكرر والرصيد السالب.
create or replace function loy_redeem(p_code_hash text, p_customer uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare c loy_pay_codes; bal int; cust loy_customers;
begin
  select * into c from loy_pay_codes where code_hash = p_code_hash for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'not_found'); end if;
  if c.used_at is not null then return jsonb_build_object('ok', false, 'error', 'used'); end if;
  if c.expires_at < now() then return jsonb_build_object('ok', false, 'error', 'expired'); end if;
  select * into cust from loy_customers where id = p_customer for update;
  if not found or cust.blocked then return jsonb_build_object('ok', false, 'error', 'blocked'); end if;
  select coalesce(sum(delta), 0) into bal from loy_ledger where customer_id = p_customer;
  if bal < c.points then
    return jsonb_build_object('ok', false, 'error', 'insufficient', 'missing', c.points - bal, 'points', c.points);
  end if;
  insert into loy_ledger (customer_id, delta, kind, ref, shop_id, amount_iqd, by)
    values (p_customer, -c.points, 'spend', c.id::text, c.shop_id, c.amount_iqd, 'customer');
  update loy_pay_codes set used_at = now(), customer_id = p_customer where id = c.id;
  return jsonb_build_object('ok', true, 'points', c.points, 'amount', c.amount_iqd, 'balance', bal - c.points);
end $$;

-- تصحيح يدوي من الإدارة: ما يخلي الرصيد سالب.
create or replace function loy_adjust(p_customer uuid, p_delta int, p_note text, p_by text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare bal int;
begin
  if p_delta = 0 then return jsonb_build_object('ok', false, 'error', 'zero'); end if;
  perform 1 from loy_customers where id = p_customer for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'not_found'); end if;
  select coalesce(sum(delta), 0) into bal from loy_ledger where customer_id = p_customer;
  if bal + p_delta < 0 then return jsonb_build_object('ok', false, 'error', 'negative', 'balance', bal); end if;
  insert into loy_ledger (customer_id, delta, kind, note, by) values (p_customer, p_delta, 'adjust', p_note, p_by);
  return jsonb_build_object('ok', true, 'balance', bal + p_delta);
end $$;

revoke all on function loy_approve_receipt(uuid, uuid, int, text) from public, anon, authenticated;
revoke all on function loy_redeem(text, uuid) from public, anon, authenticated;
revoke all on function loy_adjust(uuid, int, text, text) from public, anon, authenticated;
