import 'dart:convert';
import 'dart:typed_data';

import 'api_base.dart';
import 'models.dart';

/// واجهة الزبون: /c/*
class LoyaltyApi extends ApiBase {
  LoyaltyApi(super.baseUrl, super.tokens, {super.client});

  Future<bool> get signedIn async => ((await tokens.read()) ?? '').startsWith('c_');

  /// يرسل رمز التحقق. يرجع الرمز نفسه فقط بوضع التجربة بالسيرفر.
  Future<String?> requestOtp(String phone) async {
    final j = await post('/c/otp', {'phone': phone});
    return j['test_code'] as String?;
  }

  /// الدخول. إذا الرقم جديد والاسم فارغ يرمي ApiError(code: need_name).
  Future<Profile> login(String phone, String code, {String? name}) async {
    final j = await post('/c/login', {'phone': phone, 'code': code, if (name != null && name.trim().isNotEmpty) 'name': name.trim()});
    await tokens.write(asStr(j['token']));
    return Profile.fromJson((j['profile'] as Map).cast<String, dynamic>());
  }

  Future<void> logout() => tokens.write(null);

  Future<Me> me() async => Me.fromJson(await get('/c/me'));
  Future<List<Brand>> brands() async => Brand.list((await get('/c/brands'))['items']);
  Future<History> history() async => History.fromJson(await get('/c/history'));

  Future<List<Post>> posts({String? kind, String? shopId}) async {
    final q = <String, String>{if (kind != null) 'kind': kind, if (shopId != null) 'shop': shopId};
    final qs = q.isEmpty ? '' : '?${Uri(queryParameters: q).query}';
    return Post.list((await get('/c/posts$qs'))['items']);
  }

  Future<SubmittedReceipt> submitReceipt({required String shopId, required int amount, required String receiptNo, required Uint8List jpeg}) async {
    final j = await post('/c/receipt', {'shop_id': shopId, 'amount': amount, 'receipt_no': receiptNo.trim(), 'photo_b64': base64Encode(jpeg)});
    return SubmittedReceipt(asStr(j['id']), asInt(j['expected_points']));
  }

  Future<PayPreview> payPreview(String code) async => PayPreview.fromJson(await post('/c/pay/preview', {'code': code}));

  Future<PayResult> payConfirm(String code) async {
    final j = await post('/c/pay/confirm', {'code': code});
    return PayResult(asInt(j['points']), asInt(j['amount_iqd']), asInt(j['balance']));
  }
}
