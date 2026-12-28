import 'package:flutter/material.dart';
import 'package:mok_shared/mok_shared.dart';

import '../main.dart';

class ReceiptsScreen extends StatefulWidget {
  final VoidCallback onAuthLost;
  const ReceiptsScreen({super.key, required this.onAuthLost});
  @override
  State<ReceiptsScreen> createState() => _ReceiptsScreenState();
}

class _ReceiptsScreenState extends State<ReceiptsScreen> {
  String _st = 'pending';
  late Future<List<Receipt>> _f = _load();
  Future<List<Receipt>> _load() async {
    try {
      return await api.receipts(_st);
    } on ApiError catch (e) {
      if (e.status == 401) widget.onAuthLost();
      rethrow;
    }
  }

  void _reload() => setState(() => _f = _load());

  Future<void> _open(Receipt r) async {
    final changed = await showModalBottomSheet<bool>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => DecideSheet(receipt: r));
    if (changed == true) _reload();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'pending', label: Text('بالانتظار')),
              ButtonSegment(value: 'approved', label: Text('مقبولة')),
              ButtonSegment(value: 'rejected', label: Text('مرفوضة')),
            ],
            selected: {_st},
            onSelectionChanged: (s) {
              _st = s.first;
              _reload();
            },
          ),
        ),
        Expanded(
          child: Loader<List<Receipt>>(
            future: _f,
            onRetry: _reload,
            builder: (items) => RefreshIndicator(
              onRefresh: () async => _reload(),
              child: items.isEmpty
                  ? ListView(children: const [EmptyNote('ماكو وصولات هنا')])
                  : ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final r = items[i];
                        return ListTile(
                          onTap: r.status == 'pending' ? () => _open(r) : null,
                          leading: r.photoUrl == null
                              ? const CircleAvatar(child: Icon(Icons.receipt))
                              : ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(r.photoUrl!, width: 52, height: 52, fit: BoxFit.cover)),
                          title: Text('${r.customer} · وصل ${r.receiptNo}'),
                          subtitle: Text([
                            fmtIqd(r.amountConfirmed ?? r.amountClaimed),
                            if (r.createdAt != null) fmtDateTime(r.createdAt!),
                            if (r.reason != null && r.reason!.isNotEmpty) r.reason!,
                          ].join(' · ')),
                          trailing: r.flagged ? const Tooltip(message: 'نفس الصورة انرفعت قبل', child: Icon(Icons.warning_amber, color: kWarn)) : (r.status == 'pending' ? const Icon(Icons.chevron_left) : null),
                        );
                      },
                    ),
            ),
          ),
        ),
      ]);
}

/// تأكيد أو رفض وصل: المحل يكدر يعدّل المبلغ، والرفض يحتاج سبب.
class DecideSheet extends StatefulWidget {
  final Receipt receipt;
  const DecideSheet({super.key, required this.receipt});
  @override
  State<DecideSheet> createState() => _DecideSheetState();
}

class _DecideSheetState extends State<DecideSheet> {
  late final _amount = TextEditingController(text: '${widget.receipt.amountClaimed}');
  final _reason = TextEditingController();
  bool _busy = false;
  String? _err;

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _run(Future<String> Function() f) async {
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final done = await f();
      if (!mounted) return;
      showMsg(context, done, ok: true);
      Navigator.maybePop(context, true);
    } catch (e) {
      setState(() => _err = e is ApiError ? e.message : 'صار خطأ، حاول مرة ثانية');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _approve() {
    final a = parseAmount(_amount.text);
    if (a == null || a <= 0) return setState(() => _err = 'اكتب المبلغ الصحيح');
    _run(() async => 'انضافت ${await api.approve(widget.receipt.id, amount: a)} نقطة للزبون');
  }

  void _reject() {
    if (_reason.text.trim().isEmpty) return setState(() => _err = 'اكتب سبب الرفض');
    _run(() async {
      await api.reject(widget.receipt.id, _reason.text.trim());
      return 'انرفض الوصل';
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.receipt;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(20), children: [
        Text('${r.customer} · ${r.phone}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
        Text('وصل رقم ${r.receiptNo} · كتب الزبون ${fmtIqd(r.amountClaimed)}'),
        if (r.flagged)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('⚠️ نفس هالصورة انرفعت قبل. تأكد زين.', style: TextStyle(color: kWarn, fontWeight: FontWeight.w600)),
          ),
        if (r.photoUrl != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: InteractiveViewer(child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.network(r.photoUrl!, height: 320, fit: BoxFit.contain))),
          ),
        TextField(
          key: const Key('amount'),
          controller: _amount,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'المبلغ الصحيح على الوصل (دينار)'),
        ),
        const SizedBox(height: 12),
        TextField(key: const Key('reason'), controller: _reason, decoration: const InputDecoration(labelText: 'سبب الرفض (للرفض فقط)')),
        if (_err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_err!, style: const TextStyle(color: kBad))),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: FilledButton(onPressed: _busy ? null : _approve, child: const Text('تأكيد الوصل'))),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton(
              onPressed: _busy ? null : _reject,
              style: OutlinedButton.styleFrom(foregroundColor: kBad, minimumSize: const Size.fromHeight(52)),
              child: const Text('رفض'),
            ),
          ),
        ]),
      ]),
    );
  }
}
