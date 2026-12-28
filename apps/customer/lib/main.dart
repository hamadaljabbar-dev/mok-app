import 'package:flutter/material.dart';
import 'package:mok_shared/mok_shared.dart';

import 'screens/login_screen.dart';
import 'screens/shell.dart';

final api = LoyaltyApi(kLoyaltyBase, PrefsTokenStore('mok_customer_token'));

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CustomerApp());
}

class CustomerApp extends StatelessWidget {
  const CustomerApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'مول أوف كركوك',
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
