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
  final _phone = TextEditingController(), _pw = TextEditingController();
  bool _busy = false, _hide = true;

  @override
  void dispose() {
    _phone.dispose();
    _pw.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_phone.text.trim().isEmpty || _pw.text.isEmpty) return showMsg(context, 'اكتب الرقم وكلمة السر');
    setState(() => _busy = true);
    try {
      await api.login(_phone.text.trim(), _pw.text);
      widget.onSignedIn();
    } catch (e) {
      if (mounted) showMsg(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(24), children: [
            const SizedBox(height: 40),
            const Icon(Icons.storefront_rounded, size: 72, color: kAccent),
            const SizedBox(height: 12),
            const Text('MOK Partners', textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
            const Text('تطبيق محلات مول أوف كركوك', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
            const SizedBox(height: 8),
            const Text('ادخل بنفس حساب المسواك', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54, fontSize: 13)),
            const SizedBox(height: 32),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'رقم الموبايل', prefixIcon: Icon(Icons.phone_iphone)),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _pw,
              obscureText: _hide,
              onSubmitted: (_) => _login(),
              decoration: InputDecoration(
                labelText: 'كلمة السر',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(icon: Icon(_hide ? Icons.visibility : Icons.visibility_off), onPressed: () => setState(() => _hide = !_hide)),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _login,
              child: _busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('دخول'),
            ),
          ]),
        ),
      );
}
