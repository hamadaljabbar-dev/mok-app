import 'dart:convert';
import 'dart:typed_data';

import 'api_base.dart';
import 'models.dart';

/// واجهة البراند: الدخول من المسواك (/api/g/login) ثم /b/* من دالة النقاط.
class PartnerApi extends ApiBase {
  final String masawakBase;
  PartnerApi(super.baseUrl, super.tokens, {required this.masawakBase, super.client});

  Future<bool> get signedIn async => ((await tokens.read()) ?? '').startsWith('s_');

  /// دخول بحساب المحل بالمسواك، وبعدها يتأكد إنه مفعّل بالنقاط.
  Future<BrandInfo> login(String phone, String password) async {
    await tokens.write(null);
    final j = await send('POST', '/g/login', {'phone': phone, 'password': password}, masawakBase);
    final t = asStr(j['token']);
    if (!t.startsWith('s_')) throw const ApiError('auth', 'تعذر الدخول');
    await tokens.write(t);
    try {
      return await me();
    } on ApiError catch (e) {
      await tokens.write(null);
      if (e.status == 401) throw const ApiError('not_enabled', 'حسابك مو مفعّل ببرنامج النقاط، راجع إدارة المول');
      rethrow;
    }
  }

  Future<void> logout() => tokens.write(null);

  Future<BrandInfo> me() async => BrandInfo.fromJson(((await get('/b/me'))['brand'] as Map).cast<String, dynamic>());

  Future<List<Receipt>> receipts(String status) async => Receipt.list((await get('/b/receipts?status=$status'))['items']);

  /// amount فارغ = نفس مبلغ الزبون.
  Future<int> approve(String id, {int? amount}) async {
    final j = await post('/b/receipt-decide', {'id': id, 'action': 'approve', if (amount != null) 'amount': amount});
    return asInt(j['points']);
  }

  Future<void> reject(String id, String reason) => post('/b/receipt-decide', {'id': id, 'action': 'reject', 'reason': reason});

  Future<PayCode> newPayCode(int amountIqd) async => PayCode.fromJson(await post('/b/paycode', {'amount_iqd': amountIqd}));

  Future<PayStatus> payStatus(String id) async {
    final j = await get('/b/paycode?id=${Uri.encodeQueryComponent(id)}');
    return PayStatus(asStr(j['status']), asStr(j['customer_name']));
  }

  Future<List<Post>> posts() async => Post.list((await get('/b/posts'))['items']);

  Future<void> savePost({String? id, required String title, required String body, DateTime? endsAt, Uint8List? jpeg}) => post('/b/posts', {
        'action': id == null ? 'create' : 'update',
        if (id != null) 'id': id,
        'title': title,
        'body': body,
        'ends_at': endsAt?.toUtc().toIso8601String(),
        if (jpeg != null) 'image_b64': base64Encode(jpeg),
      });

  Future<void> deletePost(String id) => post('/b/posts', {'action': 'delete', 'id': id});

  Future<BrandReport> report(DateTime from, DateTime to) async {
    String d(DateTime x) => x.toIso8601String().substring(0, 10);
    return BrandReport.fromJson(await get('/b/report?from=${d(from)}&to=${d(to)}'));
  }
}
