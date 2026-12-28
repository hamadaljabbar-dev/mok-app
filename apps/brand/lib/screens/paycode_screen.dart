import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mok_shared/mok_shared.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../main.dart';

const int kPointValueIqd = 50; // للعرض فقط؛ السيرفر يحسب النقاط الفعلية

/// المحل يكتب المبلغ → باركود → الزبون يمسحه ويأكد.
class PayCodeScreen extends StatefulWidget {
  const PayCodeScreen({super.key});
  @override
  State<PayCodeScreen> createState() => _PayCodeScreenState();
}

class _PayCodeScreenState extends State<PayCodeScreen> {
  final _amount = TextEditingController();
  PayCode? _code;
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _make() async {
    final a = parseAmount(_amount.text);
    if (a == null || a <= 0) return showMsg(context, 'اكتب المبلغ');
    setState(() => _busy = true);
    try {
      final c = await api.newPayCode(a);
      setState(() => _code = c);
    } catch (e) {
      if (mounted) showMsg(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _code;
    if (c != null) {
      return PayCodeView(
        key: ValueKey(c.id),
        code: c,
        onDone: () => setState(() {
          _code = null;
          _amount.clear();
        }),
      );
    }
    final a = parseAmount(_amount.text) ?? 0;
    return ListView(padding: const EdgeInsets.all(20), children: [
      const Text('اكتب مبلغ الشراء اللي يريد الزبون يدفعه بالنقاط', style: TextStyle(fontSize: 16)),
      const SizedBox(height: 16),
      TextField(
        controller: _amount,
        keyboardType: TextInputType.number,
        style: const TextStyle(fontSize: 24),
        decoration: const InputDecoration(labelText: 'المبلغ (دينار)', prefixIcon: Icon(Icons.payments_outlined)),
        onChanged: (_) => setState(() {}),
      ),
      if (a > 0) Padding(padding: const EdgeInsets.only(top: 8), child: Text('= ${fmtNum(pointsFor(a, kPointValueIqd))} نقطة تقريباً', style: const TextStyle(color: kAccent))),
      const SizedBox(height: 20),
      FilledButton.icon(
        onPressed: _busy ? null : _make,
        icon: const Icon(Icons.qr_code_2),
        label: _busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('اطلع الباركود'),
      ),
      const SizedBox(height: 12),
      const Text('الباركود يشتغل 5 دقايق ولمرة وحدة.', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
    ]);
  }
}

/// يعرض الباركود ويسأل السيرفر كل ثانيتين: انتظار / تم الدفع / انتهت الصلاحية.
class PayCodeView extends StatefulWidget {
  final PayCode code;
  final VoidCallback onDone;
  final Duration pollEvery;
  const PayCodeView({super.key, required this.code, required this.onDone, this.pollEvery = const Duration(seconds: 2)});
  @override
  State<PayCodeView> createState() => _PayCodeViewState();
}

class _PayCodeViewState extends State<PayCodeView> {
  Timer? _poll, _tick;
  String _status = 'waiting';
  String _name = '';
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(widget.pollEvery, (_) => _check());
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (DateTime.now().isAfter(widget.code.expiresAt.add(const Duration(seconds: 3)))) _check();
      setState(() {});
    });
  }

  void _stop() {
    _poll?.cancel();
    _tick?.cancel();
  }

  Future<void> _check() async {
    if (_asking || _status != 'waiting') return;
    _asking = true;
    try {
      final s = await api.payStatus(widget.code.id);
      if (!mounted) return;
      if (s.status != 'waiting') {
        _stop();
        setState(() {
          _status = s.status;
          _name = s.customerName;
        });
      }
    } catch (_) {
      // الشبكة تقطع أحياناً؛ نعيد المحاولة بالدورة الجاية
    } finally {
      _asking = false;
    }
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.code;
    final left = c.expiresAt.difference(DateTime.now());
    final secs = left.isNegative ? 0 : left.inSeconds;
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text(fmtIqd(c.amountIqd), textAlign: TextAlign.center, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w700)),
      Text('${fmtNum(c.points)} نقطة', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, color: kAccent)),
      const SizedBox(height: 16),
      if (_status == 'waiting') ...[
        Center(child: QrImageView(data: c.code, size: 260, backgroundColor: Colors.white)),
        const SizedBox(height: 8),
        Text(c.digits, textAlign: TextAlign.center, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 22, letterSpacing: 4)),
        const SizedBox(height: 8),
        Text('بانتظار الزبون… باقي ${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}', textAlign: TextAlign.center),
        const SizedBox(height: 20),
        OutlinedButton(onPressed: () { _stop(); widget.onDone(); }, child: const Text('إلغاء')),
      ] else if (_status == 'paid') ...[
        const Icon(Icons.check_circle, color: kOk, size: 96),
        Text(_name.isEmpty ? 'تم الدفع' : 'تم الدفع — $_name', textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        const Text('سلّم البضاعة للزبون.', textAlign: TextAlign.center),
        const SizedBox(height: 24),
        FilledButton(onPressed: widget.onDone, child: const Text('عملية جديدة')),
      ] else ...[
        const Icon(Icons.timer_off_outlined, color: kBad, size: 96),
        const Text('انتهت الصلاحية', textAlign: TextAlign.center, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        const Text('الزبون ما دفع. اطلع باركود جديد إذا يريد.', textAlign: TextAlign.center),
        const SizedBox(height: 24),
        FilledButton(onPressed: widget.onDone, child: const Text('رجوع')),
      ],
    ]);
  }
}
