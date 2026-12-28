import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mok_shared/mok_shared.dart';

http.Response jr(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json; charset=utf-8'});

void main() {
  late List<http.Request> sent;
  LoyaltyApi api(Map<String, http.Response Function(http.Request)> routes, {String? token}) {
    sent = [];
    final c = MockClient((req) async {
      sent.add(req);
      final h = routes['${req.method} ${req.url.path.replaceFirst('/loyalty', '')}'];
      return h == null ? jr({'error': 'غير موجود', 'code': 'not_found'}, 404) : h(req);
    });
    return LoyaltyApi('https://x.test/loyalty', MemoryTokenStore(token), client: c);
  }

  test('login stores token and parses profile', () async {
    final a = api({'POST /c/login': (_) => jr({'ok': true, 'token': 'c_abc', 'profile': {'id': 'u1', 'phone': '07701234567', 'name': 'علي'}})});
    final p = await a.login('07701234567', '123456');
    expect(p.name, 'علي');
    expect(await a.tokens.read(), 'c_abc');
    expect(await a.signedIn, isTrue);
  });

  test('need_name error carries Arabic message and code', () async {
    final a = api({'POST /c/login': (_) => jr({'error': 'اكتب اسمك', 'code': 'need_name'}, 400)});
    await expectLater(a.login('07701234567', '123456'),
        throwsA(isA<ApiError>().having((e) => e.code, 'code', 'need_name').having((e) => e.message, 'message', 'اكتب اسمك')));
  });

  test('401 clears the token', () async {
    final a = api({'GET /c/me': (_) => jr({'error': 'سجّل الدخول', 'code': 'auth'}, 401)}, token: 'c_old');
    await expectLater(a.me(), throwsA(isA<ApiError>().having((e) => e.status, 'status', 401)));
    expect(await a.tokens.read(), isNull);
  });

  test('me sends bearer token and parses balance', () async {
    final a = api({'GET /c/me': (_) => jr({'ok': true, 'profile': {'id': 'u1', 'phone': '07701234567', 'name': 'علي'}, 'points': 42, 'value_iqd': 2100, 'iqd_per_point': 1000, 'point_value_iqd': 50})}, token: 'c_t');
    final m = await a.me();
    expect(m.points, 42);
    expect(m.valueIqd, 2100);
    expect(sent.single.headers['authorization'], 'Bearer c_t');
  });

  test('brands, posts and history parse', () async {
    final a = api({
      'GET /c/brands': (_) => jr({'ok': true, 'items': [{'id': 'b1', 'name': 'زارا', 'logo_url': null}]}),
      'GET /c/posts': (r) => jr({'ok': true, 'items': [{'id': 'p1', 'kind': r.url.queryParameters['kind'], 'brand': 'مول أوف كركوك', 'title': 'خصم', 'body': '', 'ends_at': '2027-01-10T00:00:00Z'}]}),
      'GET /c/history': (_) => jr({'ok': true, 'ledger': [{'id': 'l1', 'delta': -20, 'kind': 'spend', 'brand': 'زارا', 'amount_iqd': 1000, 'note': '', 'at': '2026-12-28T10:00:00Z'}], 'receipts': [{'id': 'r1', 'brand': 'زارا', 'amount_claimed': 25000, 'amount_confirmed': null, 'receipt_no': 'A1', 'status': 'pending'}]}),
    });
    expect((await a.brands()).single.name, 'زارا');
    final ps = await a.posts(kind: 'mall');
    expect(ps.single.kind, 'mall');
    expect(sent.last.url.queryParameters['kind'], 'mall');
    final h = await a.history();
    expect(h.ledger.single.title, 'شراء بالنقاط – زارا');
    expect(h.receipts.single.statusText, 'بالانتظار');
  });

  test('pay preview shows missing points when not enough', () async {
    final a = api({'POST /c/pay/preview': (_) => jr({'ok': true, 'brand': 'زارا', 'amount_iqd': 1000, 'points': 20, 'balance': 17, 'enough': false, 'missing': 3})});
    final p = await a.payPreview('MOKPAY:1234567890');
    expect(p.enough, isFalse);
    expect(p.shortText, 'ناقصك 3 نقطة');
    expect(jsonDecode(sent.single.body)['code'], 'MOKPAY:1234567890');
  });

  test('pay confirm insufficient error passes message through', () async {
    final a = api({'POST /c/pay/confirm': (_) => jr({'error': 'ناقصك 3 نقطة', 'code': 'insufficient', 'missing': 3}, 409)});
    await expectLater(a.payConfirm('1234567890'), throwsA(isA<ApiError>().having((e) => e.data['missing'], 'missing', 3).having((e) => e.message, 'm', 'ناقصك 3 نقطة')));
  });

  test('submit receipt sends base64 photo', () async {
    final a = api({'POST /c/receipt': (_) => jr({'ok': true, 'id': 'r9', 'status': 'pending', 'expected_points': 25})});
    final r = await a.submitReceipt(shopId: 'b1', amount: 25000, receiptNo: ' A1 ', jpeg: Uint8List.fromList([1, 2, 3]));
    expect(r.expectedPoints, 25);
    final b = jsonDecode(sent.single.body);
    expect(b['receipt_no'], 'A1');
    expect(b['photo_b64'], base64Encode([1, 2, 3]));
  });

  test('network failure becomes Arabic ApiError', () async {
    final a = LoyaltyApi('https://x.test/loyalty', MemoryTokenStore(), client: MockClient((_) async => throw Exception('down')));
    await expectLater(a.brands(), throwsA(isA<ApiError>().having((e) => e.code, 'code', 'network')));
  });

  test('partner login goes to masawak then checks /b/me', () async {
    final calls = <String>[];
    final c = MockClient((req) async {
      calls.add(req.url.toString());
      if (req.url.path.endsWith('/g/login')) return jr({'token': 's_x', 'profile': {}});
      return jr({'error': 'سجّل الدخول', 'code': 'auth'}, 401);
    });
    final p = PartnerApi('https://x.test/loyalty', MemoryTokenStore(), masawakBase: 'https://x.test/api', client: c);
    await expectLater(p.login('0770', 'pw'), throwsA(isA<ApiError>().having((e) => e.code, 'code', 'not_enabled')));
    expect(calls, ['https://x.test/api/g/login', 'https://x.test/loyalty/b/me']);
    expect(await p.tokens.read(), isNull);
  });

  test('partner paycode parses', () async {
    final c = MockClient((_) async => jr({'ok': true, 'id': 'k1', 'code': 'MOKPAY:0123456789', 'digits': '0123456789', 'points': 20, 'amount_iqd': 1000, 'expires_at': '2026-12-28T10:05:00Z'}));
    final p = PartnerApi('https://x.test/loyalty', MemoryTokenStore('s_x'), masawakBase: 'https://x.test/api', client: c);
    final k = await p.newPayCode(1000);
    expect(k.code, 'MOKPAY:0123456789');
    expect(k.points, 20);
  });
}
