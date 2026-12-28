import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mok_shared/mok_shared.dart';

import '../main.dart';

class LoginScreen extends StatefulWidget {
  final VoidCallback onSignedIn;
  const LoginScreen({super.key, required this.onSignedIn});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phone = TextEditingController(), _code = TextEditingController(), _name = TextEditingController();
  String? _sentTo;
  bool _needName = false, _busy = false;
  int _wait = 0;
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    _phone.dispose();
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final p = normPhone(_phone.text);
    if (p == null) return showMsg(context, 'اكتب رقم موبايل عراقي صحيح يبدأ بـ 07');
    setState(() => _busy = true);
    try {
      final test = await api.requestOtp(p);
      setState(() {
        _sentTo = p;
        _wait = 60;
      });
      _t?.cancel();
      _t = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted || _wait <= 1) t.cancel();
        if (mounted) setState(() => _wait = _wait > 0 ? _wait - 1 : 0);
      });
      if (mounted) showMsg(context, test == null ? 'وصلك رمز على الواتساب أو رسالة' : 'وضع تجربة: الرمز $test', ok: true);
    } catch (e) {
      if (mounted) showMsg(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _login() async {
    if (_code.text.trim().length != 6) return showMsg(context, 'الرمز 6 أرقام');
    if (_needName && _name.text.trim().isEmpty) return showMsg(context, 'اكتب اسمك');
    setState(() => _busy = true);
    try {
      await api.login(_sentTo!, _code.text.trim(), name: _name.text);
      widget.onSignedIn();
    } on ApiError catch (e) {
      if (e.code == 'need_name') {
        setState(() => _needName = true);
        if (mounted) showMsg(context, 'أول مرة تدخل؟ اكتب اسمك وكمّل', ok: true);
      } else if (mounted) {
        showMsg(context, e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sent = _sentTo != null;
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(24), children: [
          const SizedBox(height: 40),
          const Icon(Icons.local_mall_rounded, size: 72, color: kAccent),
          const SizedBox(height: 12),
          const Text('مول أوف كركوك', textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
          const Text('صوّر وصلك واجمع نقاط، واشتري بيها من محلات المول', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
          const SizedBox(height: 32),
          TextField(
            controller: _phone,
            enabled: !sent,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(labelText: 'رقم الموبايل', hintText: '07XXXXXXXXX', prefixIcon: Icon(Icons.phone_iphone)),
          ),
          if (sent) ...[
            const SizedBox(height: 14),
            TextField(
              controller: _code,
              keyboardType: TextInputType.number,
              textDirection: TextDirection.ltr,
              maxLength: 6,
              decoration: const InputDecoration(labelText: 'رمز التحقق', prefixIcon: Icon(Icons.lock_outline), counterText: ''),
            ),
            if (_needName) ...[
              const SizedBox(height: 14),
              TextField(controller: _name, decoration: const InputDecoration(labelText: 'اسمك', prefixIcon: Icon(Icons.person_outline))),
            ],
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy ? null : (sent ? _login : _send),
            child: _busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)) : Text(sent ? 'دخول' : 'أرسل الرمز'),
          ),
          if (sent)
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              TextButton(onPressed: _busy ? null : () => setState(() { _sentTo = null; _needName = false; _code.clear(); }), child: const Text('تغيير الرقم')),
              TextButton(onPressed: _busy || _wait > 0 ? null : _send, child: Text(_wait > 0 ? 'إعادة الإرسال بعد $_wait ث' : 'إعادة إرسال الرمز')),
            ]),
        ]),
      ),
    );
  }
}
