import 'package:flutter/material.dart';
import 'package:mok_shared/mok_shared.dart';

import 'screens/login_screen.dart';
import 'screens/shell.dart';

/// متغير حتى الاختبارات تبدّله بعميل وهمي.
PartnerApi api = PartnerApi(kLoyaltyBase, PrefsTokenStore('mok_partner_token'), masawakBase: kMasawakApiBase);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PartnerApp());
}

class PartnerApp extends StatelessWidget {
  const PartnerApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'MOK Partners',
        debugShowCheckedModeBanner: false,
        theme: mokTheme(),
        locale: mokLocale,
        supportedLocales: const [mokLocale],
        localizationsDelegates: mokLocalizations,
        home: const AuthGate(),
      );
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late Future<bool> _signed = api.signedIn;
  void _refresh() => setState(() => _signed = api.signedIn);
  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
        future: _signed,
        builder: (c, s) {
          if (!s.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
          return s.data! ? Shell(onSignedOut: _refresh) : LoginScreen(onSignedIn: _refresh);
        },
      );
}
