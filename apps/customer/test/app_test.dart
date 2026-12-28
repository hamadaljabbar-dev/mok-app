import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mok_customer/screens/pay_screen.dart';
import 'package:mok_shared/mok_shared.dart';

Widget wrap(Widget w) => MaterialApp(locale: mokLocale, supportedLocales: const [mokLocale], localizationsDelegates: mokLocalizations, home: w);

void main() {
  testWidgets('pay confirm shows «ناقصك 3 نقطة» and no pay button when not enough', (t) async {
    const p = PayPreview(brand: 'زارا', amountIqd: 1000, points: 20, balance: 17, enough: false, missing: 3);
    await t.pumpWidget(wrap(const PayConfirmScreen(digits: '0123456789', preview: p)));
    expect(find.text('ناقصك 3 نقطة'), findsOneWidget);
    expect(find.textContaining('ادفع '), findsNothing);
  });

  testWidgets('pay confirm offers pay button when enough', (t) async {
    const p = PayPreview(brand: 'زارا', amountIqd: 1000, points: 20, balance: 50, enough: true, missing: 0);
    await t.pumpWidget(wrap(const PayConfirmScreen(digits: '0123456789', preview: p)));
    expect(find.text('ادفع 20 نقطة'), findsOneWidget);
  });
}
