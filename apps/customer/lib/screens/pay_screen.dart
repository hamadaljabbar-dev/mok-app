import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:mok_shared/mok_shared.dart';

import '../main.dart';

/// يقرأ باركود الدفع من موبايل المحل، يعرض المبلغ والنقاط، والزبون يأكد.
class PayScreen extends StatefulWidget {
  const PayScreen({super.key});
  @override
  State<PayScreen> createState() => _PayScreenState();
}

class _PayScreenState extends State<PayScreen> {
  final _scanner = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _handling = false;

  @override
  void dispose() {
    _scanner.dispose();
    super.dispose();
  }

  Future<void> _handle(String raw) async {
    if (_handling) return;
    final digits = payDigits(raw);
    if (digits == null) return;
    _handling = true;
    await _scanner.stop();
    try {
      final p = await api.payPreview(digits);
      if (!mounted) return;
      final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => PayConfirmScreen(digits: digits, preview: p)));
      if (ok == true && mounted) {
        Navigator.pop(context);
        return;
      }
    } catch (e) {
      if (mounted) showMsg(context, e);
    }
    _handling = false;
    if (mounted) await _scanner.start();
  }

  Future<void> _manual() async {
    final c = TextEditingController();
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('اكتب رقم الباركود'),
        content: TextField(controller: c, keyboardType: TextInputType.number, textDirection: TextDirection.ltr, maxLength: 10, decoration: const InputDecoration(hintText: '10 أرقام تحت الباركود')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text), style: FilledButton.styleFrom(minimumSize: const Size(96, 44)), child: const Text('متابعة')),
        ],
      ),
    );
    c.dispose();
    if (v == null) return;
    if (payDigits(v) == null) {
      if (mounted) showMsg(context, 'الرقم لازم 10 أرقام');
      return;
    }
    await _handle(v);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('ادفع بالنقاط')),
        body: Column(children: [
          Expanded(
            child: Stack(fit: StackFit.expand, children: [
              MobileScanner(
                controller: _scanner,
                onDetect: (cap) {
                  for (final b in cap.barcodes) {
                    final v = b.rawValue;
                    if (v != null && payDigits(v) != null) {
                      _handle(v);
                      break;
                    }
                  }
                },
                errorBuilder: (c, e, child) => const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('ما نكدر نفتح الكاميرا. اسمح للتطبيق بالكاميرا أو اكتب الرقم يدوي.', textAlign: TextAlign.center))),
              ),
              Center(
                child: Container(width: 240, height: 240, decoration: BoxDecoration(border: Border.all(color: Colors.white, width: 3), borderRadius: BorderRadius.circular(20))),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              const Text('وجّه الكاميرا على الباركود اللي بموبايل المحل', textAlign: TextAlign.center),
              const SizedBox(height: 10),
              OutlinedButton.icon(onPressed: _manual, icon: const Icon(Icons.keyboard), label: const Text('اكتب الرقم يدوي')),
            ]),
          ),
        ]),
      );
}

class PayConfirmScreen extends StatefulWidget {
  final String digits;
  final PayPreview preview;
  const PayConfirmScreen({super.key, required this.digits, required this.preview});
  @override
  State<PayConfirmScreen> createState() => _PayConfirmScreenState();
}

class _PayConfirmScreenState extends State<PayConfirmScreen> {
  bool _busy = false;
  PayResult? _done;

  Future<void> _pay() async {
    setState(() => _busy = true);
    try {
      final r = await api.payConfirm(widget.digits);
      setState(() => _done = r);
    } catch (e) {
      if (mounted) showMsg(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.preview;
    final done = _done;
    return Scaffold(
      appBar: AppBar(title: const Text('تأكيد الدفع'), automaticallyImplyLeading: done == null),
      body: ListView(padding: const EdgeInsets.all(24), children: [
        if (done != null) ...[
          const Icon(Icons.check_circle, color: kOk, size: 88),
          const SizedBox(height: 12),
          const Text('تم الدفع', textAlign: TextAlign.center, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text('دفعت ${fmtIqd(done.amountIqd)} بـ ${fmtNum(done.points)} نقطة عند ${p.brand}', textAlign: TextAlign.center),
          Text('رصيدك الحالي: ${fmtNum(done.balance)} نقطة', textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
          const SizedBox(height: 28),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('تمام')),
        ] else ...[
          Text(p.brand, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, color: kAccent, fontWeight: FontWeight.w600)),
          const SizedBox(height: 16),
          Text(fmtIqd(p.amountIqd), textAlign: TextAlign.center, style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w700)),
          Text('= ${fmtNum(p.points)} نقطة', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18)),
          const SizedBox(height: 8),
          Text('رصيدك: ${fmtNum(p.balance)} نقطة', textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
          const SizedBox(height: 28),
          if (!p.enough) ...[
            Card(
              color: const Color(0xFFFFEEF1),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(p.shortText!, textAlign: TextAlign.center, style: const TextStyle(color: kBad, fontSize: 18, fontWeight: FontWeight.w700)),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: () => Navigator.pop(context, false), child: const Text('رجوع')),
          ] else ...[
            FilledButton(
              onPressed: _busy ? null : _pay,
              child: _busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)) : Text('ادفع ${fmtNum(p.points)} نقطة'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('إلغاء')),
          ],
        ],
      ]),
    );
  }
}
