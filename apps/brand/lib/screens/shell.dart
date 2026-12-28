import 'package:flutter/material.dart';
import 'package:mok_shared/mok_shared.dart';

import '../main.dart';
import 'offers_screen.dart';
import 'paycode_screen.dart';
import 'receipts_screen.dart';
import 'report_screen.dart';

class Shell extends StatefulWidget {
  final VoidCallback onSignedOut;
  const Shell({super.key, required this.onSignedOut});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _i = 0;

  Future<void> _logout() async {
    if (await confirmDialog(context, 'تسجيل الخروج', 'تريد تطلع من حساب المحل؟', ok: 'خروج')) {
      await api.logout();
      widget.onSignedOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    const titles = ['الوصولات', 'قبض بالنقاط', 'عروضي', 'التقرير'];
    return Scaffold(
      appBar: AppBar(title: Text(titles[_i]), actions: [IconButton(tooltip: 'خروج', icon: const Icon(Icons.logout), onPressed: _logout)]),
      body: IndexedStack(index: _i, children: [
        ReceiptsScreen(onAuthLost: widget.onSignedOut),
        const PayCodeScreen(),
        const OffersScreen(),
        const ReportScreen(),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _i,
        onDestinationSelected: (i) => setState(() => _i = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'الوصولات'),
          NavigationDestination(icon: Icon(Icons.qr_code_2), label: 'قبض'),
          NavigationDestination(icon: Icon(Icons.local_offer_outlined), selectedIcon: Icon(Icons.local_offer), label: 'عروضي'),
          NavigationDestination(icon: Icon(Icons.bar_chart), label: 'التقرير'),
        ],
      ),
    );
  }
}
