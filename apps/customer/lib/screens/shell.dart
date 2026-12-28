import 'package:flutter/material.dart';

import 'history_screen.dart';
import 'home_screen.dart';
import 'offers_screen.dart';

class Shell extends StatefulWidget {
  final VoidCallback onSignedOut;
  const Shell({super.key, required this.onSignedOut});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _i = 0;
  @override
  Widget build(BuildContext context) {
    final pages = [HomeScreen(onSignedOut: widget.onSignedOut), const OffersScreen(), const HistoryScreen()];
    return Scaffold(
      body: IndexedStack(index: _i, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _i,
        onDestinationSelected: (i) => setState(() => _i = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'الرئيسية'),
          NavigationDestination(icon: Icon(Icons.local_offer_outlined), selectedIcon: Icon(Icons.local_offer), label: 'العروض'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'السجل'),
        ],
      ),
    );
  }
}
