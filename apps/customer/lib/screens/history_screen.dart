import 'package:flutter/material.dart';
import 'package:mok_shared/mok_shared.dart';

import '../main.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late Future<History> _f = api.history();
  void _reload() => setState(() => _f = api.history());

  Color _stColor(String s) => switch (s) { 'approved' => kOk, 'rejected' => kBad, _ => kWarn };

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(title: const Text('السجل'), bottom: const TabBar(tabs: [Tab(text: 'النقاط'), Tab(text: 'وصولاتي')])),
          body: Loader<History>(
            future: _f,
            onRetry: _reload,
            builder: (h) => TabBarView(children: [
              RefreshIndicator(
                onRefresh: () async => _reload(),
                child: h.ledger.isEmpty
                    ? ListView(children: const [EmptyNote('ماكو حركة نقاط بعد')])
                    : ListView.separated(
                        itemCount: h.ledger.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final l = h.ledger[i];
                          final plus = l.delta > 0;
                          return ListTile(
                            leading: CircleAvatar(backgroundColor: (plus ? kOk : kAccent).withValues(alpha: .12), child: Icon(plus ? Icons.add : Icons.shopping_bag_outlined, color: plus ? kOk : kAccent)),
                            title: Text(l.title),
                            subtitle: Text([if (l.at != null) fmtDateTime(l.at!), if (l.amountIqd != null) fmtIqd(l.amountIqd!)].join(' · ')),
                            trailing: Text('${plus ? '+' : ''}${fmtNum(l.delta)}', textDirection: TextDirection.ltr, style: TextStyle(fontWeight: FontWeight.w700, color: plus ? kOk : kBad)),
                          );
                        },
                      ),
              ),
              RefreshIndicator(
                onRefresh: () async => _reload(),
                child: h.receipts.isEmpty
                    ? ListView(children: const [EmptyNote('ما رفعت وصولات بعد', icon: Icons.receipt_long_outlined)])
                    : ListView.separated(
                        itemCount: h.receipts.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final r = h.receipts[i];
                          return ListTile(
                            title: Text('${r.brand} · وصل ${r.receiptNo}'),
                            subtitle: Text([
                              fmtIqd(r.amountConfirmed ?? r.amountClaimed),
                              if (r.createdAt != null) fmtDate(r.createdAt!),
                              if (r.reason != null && r.reason!.isNotEmpty) 'السبب: ${r.reason}',
                            ].join(' · ')),
                            trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                              Text(r.statusText, style: TextStyle(color: _stColor(r.status), fontWeight: FontWeight.w600)),
                              if (r.points != null) Text('+${r.points} نقطة', style: const TextStyle(fontSize: 12)),
                            ]),
                          );
                        },
                      ),
              ),
            ]),
          ),
        ),
      );
}
