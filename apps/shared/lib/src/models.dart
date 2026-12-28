import 'api_base.dart';
import 'rules.dart';

List<Map<String, dynamic>> _list(Object? v) => v is List ? v.whereType<Map<String, dynamic>>().toList() : const [];

class Profile {
  final String id, phone, name;
  const Profile({required this.id, required this.phone, required this.name});
  factory Profile.fromJson(Map<String, dynamic> j) => Profile(id: asStr(j['id']), phone: asStr(j['phone']), name: asStr(j['name']));
}

class Me {
  final Profile profile;
  final int points, valueIqd, iqdPerPoint, pointValueIqd;
  const Me({required this.profile, required this.points, required this.valueIqd, required this.iqdPerPoint, required this.pointValueIqd});
  factory Me.fromJson(Map<String, dynamic> j) => Me(
        profile: Profile.fromJson((j['profile'] as Map?)?.cast<String, dynamic>() ?? const {}),
        points: asInt(j['points']),
        valueIqd: asInt(j['value_iqd']),
        iqdPerPoint: asInt(j['iqd_per_point']) == 0 ? 1000 : asInt(j['iqd_per_point']),
        pointValueIqd: asInt(j['point_value_iqd']) == 0 ? 50 : asInt(j['point_value_iqd']),
      );
}

class Brand {
  final String id, name;
  final String? logoUrl;
  const Brand({required this.id, required this.name, this.logoUrl});
  factory Brand.fromJson(Map<String, dynamic> j) => Brand(id: asStr(j['id']), name: asStr(j['name']), logoUrl: j['logo_url'] as String?);
  static List<Brand> list(Object? v) => _list(v).map(Brand.fromJson).toList();
}

class Receipt {
  final String id, brand, receiptNo, status, customer, phone;
  final int amountClaimed;
  final int? amountConfirmed, points;
  final String? reason, photoUrl;
  final bool flagged;
  final DateTime? createdAt;
  const Receipt({required this.id, required this.brand, required this.receiptNo, required this.status, required this.amountClaimed,
      this.amountConfirmed, this.points, this.reason, this.photoUrl, this.flagged = false, this.createdAt, this.customer = '', this.phone = ''});
  factory Receipt.fromJson(Map<String, dynamic> j) => Receipt(
        id: asStr(j['id']),
        brand: asStr(j['brand']),
        receiptNo: asStr(j['receipt_no']),
        status: asStr(j['status']),
        amountClaimed: asInt(j['amount_claimed']),
        amountConfirmed: asIntOrNull(j['amount_confirmed']),
        points: asIntOrNull(j['points']),
        reason: j['reason'] as String?,
        photoUrl: j['photo_url'] as String?,
        flagged: j['flagged'] == true,
        createdAt: asDate(j['created_at']),
        customer: asStr(j['customer']),
        phone: asStr(j['phone']),
      );
  static List<Receipt> list(Object? v) => _list(v).map(Receipt.fromJson).toList();
  String get statusText => switch (status) { 'approved' => 'مقبول', 'rejected' => 'مرفوض', _ => 'بالانتظار' };
}

class LedgerEntry {
  final String id, kind, brand, note;
  final int delta;
  final int? amountIqd;
  final DateTime? at;
  const LedgerEntry({required this.id, required this.kind, required this.brand, required this.note, required this.delta, this.amountIqd, this.at});
  factory LedgerEntry.fromJson(Map<String, dynamic> j) => LedgerEntry(
      id: asStr(j['id']), kind: asStr(j['kind']), brand: asStr(j['brand']), note: asStr(j['note']),
      delta: asInt(j['delta']), amountIqd: asIntOrNull(j['amount_iqd']), at: asDate(j['at']));
  String get title => switch (kind) {
        'earn' => 'نقاط من وصل${brand.isEmpty ? '' : ' – $brand'}',
        'spend' => 'شراء بالنقاط${brand.isEmpty ? '' : ' – $brand'}',
        _ => note.isEmpty ? 'تصحيح من إدارة المول' : 'تصحيح: $note',
      };
}

class History {
  final List<LedgerEntry> ledger;
  final List<Receipt> receipts;
  const History(this.ledger, this.receipts);
  factory History.fromJson(Map<String, dynamic> j) => History(_list(j['ledger']).map(LedgerEntry.fromJson).toList(), Receipt.list(j['receipts']));
}

class SubmittedReceipt {
  final String id;
  final int expectedPoints;
  const SubmittedReceipt(this.id, this.expectedPoints);
}

class PayPreview {
  final String brand;
  final int amountIqd, points, balance, missing;
  final bool enough;
  const PayPreview({required this.brand, required this.amountIqd, required this.points, required this.balance, required this.enough, required this.missing});
  factory PayPreview.fromJson(Map<String, dynamic> j) => PayPreview(
      brand: asStr(j['brand']), amountIqd: asInt(j['amount_iqd']), points: asInt(j['points']),
      balance: asInt(j['balance']), enough: j['enough'] == true, missing: asInt(j['missing']));
  /// النص اللي ينعرض إذا الرصيد ما يكفي، وإلا null.
  String? get shortText => enough ? null : missingText(missing);
}

class PayResult {
  final int points, amountIqd, balance;
  const PayResult(this.points, this.amountIqd, this.balance);
}

class Post {
  final String id, kind, brand, title, body;
  final String? shopId, imageUrl;
  final DateTime? endsAt, createdAt;
  const Post({required this.id, required this.kind, required this.brand, required this.title, required this.body, this.shopId, this.imageUrl, this.endsAt, this.createdAt});
  factory Post.fromJson(Map<String, dynamic> j) => Post(
      id: asStr(j['id']), kind: asStr(j['kind']), brand: asStr(j['brand']), title: asStr(j['title']), body: asStr(j['body']),
      shopId: j['shop_id'] as String?, imageUrl: j['image_url'] as String?, endsAt: asDate(j['ends_at']), createdAt: asDate(j['created_at']));
  static List<Post> list(Object? v) => _list(v).map(Post.fromJson).toList();
}

/// للبراند: باركود الدفع اللي انطلع.
class PayCode {
  final String id, code, digits;
  final int points, amountIqd;
  final DateTime expiresAt;
  const PayCode({required this.id, required this.code, required this.digits, required this.points, required this.amountIqd, required this.expiresAt});
  factory PayCode.fromJson(Map<String, dynamic> j) => PayCode(
      id: asStr(j['id']), code: asStr(j['code']), digits: asStr(j['digits']), points: asInt(j['points']),
      amountIqd: asInt(j['amount_iqd']), expiresAt: asDate(j['expires_at']) ?? DateTime.now().add(const Duration(minutes: 5)));
}

class PayStatus {
  final String status; // waiting | paid | expired
  final String customerName;
  const PayStatus(this.status, this.customerName);
}

class BrandInfo {
  final String id, shop, name, displayName;
  const BrandInfo({required this.id, required this.shop, required this.name, required this.displayName});
  factory BrandInfo.fromJson(Map<String, dynamic> j) =>
      BrandInfo(id: asStr(j['id']), shop: asStr(j['shop']), name: asStr(j['name']), displayName: asStr(j['display_name']));
}

class BrandReport {
  final int receipts, pointsGiven, pointsSpent, dueIqd, salesIqd;
  const BrandReport({this.receipts = 0, this.pointsGiven = 0, this.pointsSpent = 0, this.dueIqd = 0, this.salesIqd = 0});
  factory BrandReport.fromJson(Map<String, dynamic> j) {
    final b = _list(j['brands']);
    if (b.isEmpty) return const BrandReport();
    final x = b.first;
    return BrandReport(receipts: asInt(x['receipts']), pointsGiven: asInt(x['points_given']), pointsSpent: asInt(x['points_spent']), dueIqd: asInt(x['due_iqd']), salesIqd: asInt(x['sales_iqd']));
  }
}
