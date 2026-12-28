import 'package:flutter/material.dart';
import 'package:mok_shared/mok_shared.dart';

import '../main.dart';

class OffersScreen extends StatefulWidget {
  const OffersScreen({super.key});
  @override
  State<OffersScreen> createState() => _OffersScreenState();
}

class _OffersScreenState extends State<OffersScreen> {
  String? _shop;
  late Future<(List<Brand>, List<Post>)> _f = _load();
  Future<(List<Brand>, List<Post>)> _load() async {
    final r = await Future.wait([api.brands(), api.posts(kind: 'brand', shopId: _shop)]);
    return (r[0] as List<Brand>, r[1] as List<Post>);
  }

  void _reload() => setState(() => _f = _load());

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('عروض المحلات')),
        body: Loader<(List<Brand>, List<Post>)>(
          future: _f,
          onRetry: _reload,
          builder: (d) {
            final (brands, posts) = d;
            return RefreshIndicator(
              onRefresh: () async => _reload(),
              child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
                SizedBox(
                  height: 56,
                  child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(label: const Text('الكل'), selected: _shop == null, onSelected: (_) { _shop = null; _reload(); }),
                    ),
                    for (final b in brands)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: ChoiceChip(label: Text(b.name), selected: _shop == b.id, onSelected: (_) { _shop = b.id; _reload(); }),
                      ),
                  ]),
                ),
                if (posts.isEmpty) const EmptyNote('ماكو عروض هسة', icon: Icons.local_offer_outlined),
                for (final p in posts) PostCard(brand: p.brand, title: p.title, body: p.body, imageUrl: p.imageUrl, endsAt: p.endsAt),
              ]),
            );
          },
        ),
      );
}
