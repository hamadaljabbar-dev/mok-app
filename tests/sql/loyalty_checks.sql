-- فحوصات قاعدة البيانات. تشتغل كلها داخل كتلة وحدة تنتهي بخطأ مقصود حتى كل التغييرات ترجع (rollback).
-- النتيجة تطلع برسالة الخطأ: CHECKS {...}. كل قيمة لازم تكون true.
do $$
declare
  shop uuid; shop2 uuid; cust uuid; rid uuid; rid2 uuid; res jsonb; out jsonb := '{}'; ok boolean;
begin
  insert into gate_shops (phone, name, shop, sec, salt, pw_hash, status)
    values ('+9640000000001', 't', 'TEST SHOP', 'shop', 's', 'h', 'approved') returning id into shop;
  insert into gate_shops (phone, name, shop, sec, salt, pw_hash, status)
    values ('+9640000000002', 't2', 'TEST SHOP 2', 'shop', 's', 'h', 'approved') returning id into shop2;
  insert into loy_customers (phone, name) values ('07000000001', 'tester') returning id into cust;

  -- approve_points: 25,500 دينار = 25 نقطة
  insert into loy_receipts (customer_id, shop_id, amount_claimed, receipt_no) values (cust, shop, 25500, 'A-1') returning id into rid;
  res := loy_approve_receipt(rid, shop, null, 'test');
  out := out || jsonb_build_object('approve_points', (res->>'points')::int = 25
    and (select points from loy_balances where customer_id = cust) = 25);

  -- brand_scope: براند ثاني ما يكدر يقبل وصل غيره
  insert into loy_receipts (customer_id, shop_id, amount_claimed, receipt_no) values (cust, shop, 3000, 'A-2') returning id into rid2;
  res := loy_approve_receipt(rid2, shop2, null, 'test');
  out := out || jsonb_build_object('brand_scope', res->>'error' = 'forbidden');

  -- approve_duplicate_no: نفس رقم الوصل لنفس البراند ما ينضاف مرة ثانية
  begin
    insert into loy_receipts (customer_id, shop_id, amount_claimed, receipt_no) values (cust, shop, 1000, 'a-1');
    ok := false;
  exception when unique_violation then ok := true; end;
  out := out || jsonb_build_object('approve_duplicate_no', ok);

  -- redeem: 1,000 دينار = 20 نقطة
  insert into loy_pay_codes (code_hash, shop_id, amount_iqd, points, expires_at) values ('h1', shop, 1000, 20, now() + interval '5 min');
  res := loy_redeem('h1', cust);
  out := out || jsonb_build_object('redeem_ok', (res->>'ok')::boolean and (res->>'balance')::int = 5);
  res := loy_redeem('h1', cust);
  out := out || jsonb_build_object('redeem_twice', res->>'error' = 'used');

  insert into loy_pay_codes (code_hash, shop_id, amount_iqd, points, expires_at) values ('h2', shop, 400, 8, now() + interval '5 min');
  res := loy_redeem('h2', cust);
  out := out || jsonb_build_object('redeem_insufficient', res->>'error' = 'insufficient' and (res->>'missing')::int = 3
    and (select points from loy_balances where customer_id = cust) = 5);

  insert into loy_pay_codes (code_hash, shop_id, amount_iqd, points, expires_at) values ('h3', shop, 50, 1, now() - interval '1 second');
  res := loy_redeem('h3', cust);
  out := out || jsonb_build_object('redeem_expired', res->>'error' = 'expired');

  res := loy_adjust(cust, -6, 'x', 'test');
  out := out || jsonb_build_object('adjust_negative', res->>'error' = 'negative');

  begin
    update loy_ledger set delta = 999 where customer_id = cust;
    ok := false;
  exception when others then ok := true; end;
  out := out || jsonb_build_object('ledger_immutable', ok);

  raise exception 'CHECKS %', out;
end $$;
