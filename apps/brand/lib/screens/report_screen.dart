import 'package:flutter/material.dart';
import 'package:mok_shared/mok_shared.dart';

import '../main.dart';

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});
  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  late DateTimeRange _r = DateTimeRange(start: DateTime(DateTime.now().year, DateTime.now().month, 1), end: DateTime.now());
  late Future<BrandReport> _f = api.report(_r.start, _r.end);
  void _reload() => setState(() => _f = api.report(_r.start, _r.end));

  Future<void> _pick() async {
    final r = await showDateRangePicker(context: context, firstDate: DateTime(2026), lastDate: DateTime.now(), initialDateRange: _r);
    if (r != null) {
      _r = r;
      _reload();
    }
  }

  Widget _kpi(String t, String v, IconData i) => Card(
        child: ListTile(leading: Icon(i, color: kAccent), title: Text(t), trailing: Text(v, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
      );

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(12), children: [
        OutlinedButton.icon(onPressed: _pick, icon: const Icon(Icons.date_range), label: Text('${fmtDate(_r.start)} ← ${fmtDate(_r.end)}')),
        const SizedBox(height: 12),
        Loader<BrandReport>(
          future: _f,
          onRetry: _reload,
          builder: (b) => Column(children: [
            _kpi('وصولات مأكدة', fmtNum(b.receipts), Icons.receipt_long),
            _kpi('مبيعات الوصولات', fmtIqd(b.salesIqd), Icons.trending_up),
            _kpi('نقاط انطت لزبائنك', fmtNum(b.pointsGiven), Icons.add_circle_outline),
            _kpi('نقاط صرفوها عندك', fmtNum(b.pointsSpent), Icons.shopping_bag_outlined),
            _kpi('مستحق لك من المول', fmtIqd(b.dueIqd), Icons.account_balance_wallet_outlined),
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text('«مستحق لك» = قيمة المشتريات اللي انطلبت بالنقاط عندك، المول يسددها لك بالتسوية.', style: TextStyle(color: Colors.black54, fontSize: 13)),
            ),
          ]),
        ),
      ]);
}
