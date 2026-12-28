/// قواعد الواجهة (نفس قواعد السيرفر، للتنبيه قبل الإرسال فقط).

String missingText(int missing) => 'ناقصك $missing نقطة';

/// يرجع رسالة الخطأ أو null إذا الوصل جاهز للإرسال.
String? validateReceipt({required String? shopId, required int? amount, required String receiptNo, required bool hasPhoto, int minAmount = 1000}) {
  if (shopId == null || shopId.isEmpty) return 'اختار البراند';
  if (amount == null || amount < minAmount) return 'المبلغ لازم يكون ${fmtNum(minAmount)} دينار أو أكثر';
  if (receiptNo.trim().isEmpty) return 'اكتب رقم الوصل';
  if (!hasPhoto) return 'صوّر الوصل';
  return null;
}

const int kMaxPhotoBytes = 1500000;

/// يوحّد رقم الموبايل العراقي إلى 07XXXXXXXXX أو null.
String? normPhone(String p) {
  final digits = StringBuffer();
  for (final r in p.runes) {
    final c = String.fromCharCode(r);
    final i = '0123456789'.indexOf(c);
    final a = '٠١٢٣٤٥٦٧٨٩'.indexOf(c);
    if (i >= 0) digits.write(i);
    if (a >= 0) digits.write(a);
  }
  var d = digits.toString();
  if (d.startsWith('00964')) {
    d = d.substring(5);
  } else if (d.startsWith('964')) {
    d = d.substring(3);
  }
  if (d.startsWith('7') && d.length == 10) d = '0$d';
  return RegExp(r'^07[3-9]\d{8}$').hasMatch(d) ? d : null;
}

/// يقرأ رقم عربي أو إنكليزي مع الفواصل.
int? parseAmount(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    final c = String.fromCharCode(r);
    final i = '0123456789'.indexOf(c);
    final a = '٠١٢٣٤٥٦٧٨٩'.indexOf(c);
    if (i >= 0) b.write(i);
    if (a >= 0) b.write(a);
  }
  return b.isEmpty ? null : int.tryParse(b.toString());
}

String fmtNum(int n) {
  final s = n.abs().toString();
  final out = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
    out.write(s[i]);
  }
  return out.toString();
}

String fmtIqd(int n) => '${fmtNum(n)} د.ع';

/// نقاط الصرف لمبلغ (تقريب لفوك) — للعرض عند البراند قبل إصدار الباركود.
int pointsFor(int amountIqd, int pointValueIqd) => (amountIqd + pointValueIqd - 1) ~/ pointValueIqd;

/// يستخرج الأرقام العشرة من محتوى الباركود MOKPAY:XXXXXXXXXX أو من إدخال يدوي.
String? payDigits(String raw) {
  final s = raw.trim().replaceFirst(RegExp(r'^MOKPAY:', caseSensitive: false), '');
  final d = s.replaceAll(RegExp(r'\D'), '');
  return d.length == 10 ? d : null;
}
