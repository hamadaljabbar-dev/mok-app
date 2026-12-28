import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mok_partners/main.dart' as app;
import 'package:mok_partners/screens/paycode_screen.dart';
import 'package:mok_partners/screens/receipts_screen.dart';
import 'package:mok_shared/mok_shared.dart';

http.Response jr(Object b, [int s = 200]) => http.Response.bytes(utf8.encode(jsonEncode(b)), s, headers: {'content-type': 'application/json; charset=utf-8'});

Widget wrap(Widget w) => MaterialApp(locale: mokLocale, supportedLocales: const [mokLocale], localizationsDelegates: mokLocalizations, home: Scaffold(body: w));

final sent = <http.Request>[];
void useApi(http.Response Function(http.Request) h) {
  sent.clear();
  app.api = PartnerApi('https://x.test/loyalty', MemoryTokenStore('s_t'), masawakBase: 'https://x.test/api', client: MockClient((r) async {
    sent.add(r);
    return h(r);
  }));
}

PayCode code() => PayCode(id: 'k1', code: 'MOKPAY:0123456789', digits: '0123456789', points: 20, amountIqd: 1000, expiresAt: DateTime.now().add(const Duration(minutes: 5)));

const receipt = Receipt(id: 'r1', brand: 'زارا', receiptNo: 'A1', status: 'pending', amountClaimed: 25000, customer: 'علي', phone: '0770****567');

void main() {
  testWidgets('paycode shows «تم الدفع — name» on paid', (t) async {
    useApi((_) => jr({'ok': true, 'status': 'paid', 'customer_name': 'علي', 'amount_iqd': 1000, 'points': 20}));
    await t.pumpWidget(wrap(PayCodeView(code: code(), onDone: () {})));
    await t.pump(const Duration(seconds: 2));
    await t.pump();
    expect(find.text('تم الدفع — علي'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('paycode shows «انتهت الصلاحية» on expired', (t) async {
    useApi((_) => jr({'ok': true, 'status': 'expired'}));
    await t.pumpWidget(wrap(PayCodeView(code: code(), onDone: () {})));
    await t.pump(const Duration(seconds: 2));
    await t.pump();
    expect(find.text('انتهت الصلاحية'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('approve sends the edited amount', (t) async {
    useApi((_) => jr({'ok': true, 'points': 20, 'amount': 20000}));
    await t.pumpWidget(wrap(const DecideSheet(receipt: receipt)));
    await t.enterText(find.byKey(const Key('amount')), '20000');
    await t.tap(find.text('تأكيد الوصل'));
    await t.pumpAndSettle();
    final b = jsonDecode(sent.single.body);
    expect(b['action'], 'approve');
    expect(b['amount'], 20000);
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
  });

  testWidgets('reject requires a reason', (t) async {
    useApi((_) => jr({'ok': true}));
    await t.pumpWidget(wrap(const DecideSheet(receipt: receipt)));
    await t.tap(find.text('رفض'));
    await t.pump();
    expect(find.text('اكتب سبب الرفض'), findsOneWidget);
    expect(sent, isEmpty);
    await t.enterText(find.byKey(const Key('reason')), 'المبلغ مو مطابق');
    await t.tap(find.text('رفض'));
    await t.pumpAndSettle();
    expect(jsonDecode(sent.single.body)['reason'], 'المبلغ مو مطابق');
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
  });
}
