import 'package:flutter_test/flutter_test.dart';
import 'package:mok_shared/mok_shared.dart';

void main() {
  test('receipt form blocks amount under 1000', () {
    expect(validateReceipt(shopId: 'b', amount: 999, receiptNo: 'A1', hasPhoto: true), 'المبلغ لازم يكون 1,000 دينار أو أكثر');
    expect(validateReceipt(shopId: 'b', amount: null, receiptNo: 'A1', hasPhoto: true), isNotNull);
  });
  test('receipt form blocks empty receipt number', () {
    expect(validateReceipt(shopId: 'b', amount: 5000, receiptNo: '  ', hasPhoto: true), 'اكتب رقم الوصل');
  });
  test('receipt form needs brand and photo', () {
    expect(validateReceipt(shopId: null, amount: 5000, receiptNo: 'A1', hasPhoto: true), 'اختار البراند');
    expect(validateReceipt(shopId: 'b', amount: 5000, receiptNo: 'A1', hasPhoto: false), 'صوّر الوصل');
    expect(validateReceipt(shopId: 'b', amount: 5000, receiptNo: 'A1', hasPhoto: true), isNull);
  });
  test('missing text', () => expect(missingText(3), 'ناقصك 3 نقطة'));
  test('phone normalisation incl. Arabic digits', () {
    expect(normPhone('+964 770 123 4567'), '07701234567');
    expect(normPhone('٠٧٧٠١٢٣٤٥٦٧'), '07701234567');
    expect(normPhone('07201234567'), isNull);
  });
  test('amount parse and format', () {
    expect(parseAmount('٢٥,٠٠٠'), 25000);
    expect(fmtNum(1234567), '1,234,567');
    expect(fmtNum(-20), '-20');
  });
  test('points for spend rounds up', () {
    expect(pointsFor(1000, 50), 20);
    expect(pointsFor(1010, 50), 21);
  });
  test('pay digits from QR or manual input', () {
    expect(payDigits('MOKPAY:0123456789'), '0123456789');
    expect(payDigits('01234 56789'), '0123456789');
    expect(payDigits('123'), isNull);
  });
}
