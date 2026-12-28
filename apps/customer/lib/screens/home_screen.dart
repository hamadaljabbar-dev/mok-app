import 'package:flutter/material.dart';
import 'package:mok_shared/mok_shared.dart';

import '../main.dart';
import 'add_receipt_screen.dart';
import 'pay_screen.dart';

class HomeScreen extends StatefulWidget {
  final VoidCallback onSignedOut;
  const HomeScreen({super.key, required this.onSignedOut});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<(Me, List<Post>)> _f = _load();
  Future<(Me, List<Post>)> _load() async {
    try {
      final r = await Future.wait([api.me(), api.posts(kind: 'mall')]);
      return (r[0] as Me, r[1] as List<Post>);
    } on ApiError catch (e) {
      if (e.status == 401) widget.onSignedOut();
      rethrow;
    }
  }

  Future<void> _reload() async {
    setState(() => _f = _load());
    try {
      await _f;
    } catch (_) {}
  }

  Future<void> _open(Widget w) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('مول أوف كركوك'), actions: [
          IconButton(
            tooltip: 'خروج',
            icon: const Icon(Icons.logout),
            onPressed: () async {
              if (await confirmDialog(context, 'تسجيل الخروج', 'تريد تطلع من حسابك؟ نقاطك تبقى محفوظة.', ok: 'خروج')) {
                await api.logout();
                widget.onSignedOut();
              }
            },
          ),
        ]),
        body: Loader<(Me, List<Post>)>(
          future: _f,
          onRetry: _reload,
          builder: (d) {
            final (me, posts) = d;
            return RefreshIndicator(
              onRefresh: _reload,
              child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
                _BalanceCard(me: me),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(children: [
                    Expanded(child: FilledButton.icon(onPressed: () => _open(const AddReceiptScreen()), icon: const Icon(Icons.photo_camera), label: const Text('صوّر وصل'))),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: () => _open(const PayScreen()),
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                        icon: const Icon(Icons.qr_code_scanner),
                        label: const Text('ادفع بالنقاط'),
                      ),
                    ),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 4),
                  child: Text('حملات المول', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                ),
                if (posts.isEmpty) const EmptyNote('ماكو حملات هسة، تابعنا قريباً', icon: Icons.campaign_outlined),
                for (final p in posts) PostCard(brand: p.brand, title: p.title, body: p.body, imageUrl: p.imageUrl, endsAt: p.endsAt),
              ]),
            );
          },
        ),
      );
}

class _BalanceCard extends StatelessWidget {
  final Me me;
  const _BalanceCard({required this.me});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), gradient: const LinearGradient(colors: [kAccent, kAccent2])),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('هلا ${me.profile.name}', style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(fmtNum(me.points), style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w700)),
            const SizedBox(width: 8),
            const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('نقطة', style: TextStyle(color: Colors.white, fontSize: 18))),
          ]),
          Text('تسوى ${fmtIqd(me.valueIqd)} بمحلات المول', style: const TextStyle(color: Colors.white)),
          const SizedBox(height: 10),
          Text('كل ${fmtNum(me.iqdPerPoint)} دينار تشتريها = نقطة', style: const TextStyle(color: Colors.white70, fontSize: 13)),
        ]),
      );
}
