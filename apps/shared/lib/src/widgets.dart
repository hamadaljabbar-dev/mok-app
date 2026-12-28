import 'package:flutter/material.dart';

import 'api_base.dart';
import 'theme.dart';

void showMsg(BuildContext context, Object e, {bool ok = false}) {
  final m = e is ApiError ? e.message : (e is String ? e : 'صار خطأ، حاول مرة ثانية');
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m), backgroundColor: ok ? kOk : kBad));
}

Future<bool> confirmDialog(BuildContext context, String title, String body, {String ok = 'تأكيد'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(c, true), style: FilledButton.styleFrom(minimumSize: const Size(96, 44)), child: Text(ok)),
      ],
    ),
  );
  return r == true;
}

/// يبني FutureBuilder مع تحميل وخطأ وزر إعادة.
class Loader<T> extends StatelessWidget {
  final Future<T> future;
  final Widget Function(T data) builder;
  final VoidCallback onRetry;
  const Loader({super.key, required this.future, required this.builder, required this.onRetry});
  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: future,
        builder: (c, s) {
          if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (s.hasError) {
            final m = s.error is ApiError ? (s.error as ApiError).message : 'صار خطأ';
            return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(m, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: onRetry, style: OutlinedButton.styleFrom(minimumSize: const Size(140, 44)), child: const Text('إعادة المحاولة')),
            ]));
          }
          return builder(s.data as T);
        },
      );
}

class EmptyNote extends StatelessWidget {
  final String text;
  final IconData icon;
  const EmptyNote(this.text, {super.key, this.icon = Icons.inbox_outlined});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 48, color: Colors.black26),
            const SizedBox(height: 8),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
          ]),
        ),
      );
}

/// بطاقة منشور (حملة أو عرض) مع صورة اختيارية.
class PostCard extends StatelessWidget {
  final String brand, title, body;
  final String? imageUrl;
  final DateTime? endsAt;
  final Widget? trailing;
  const PostCard({super.key, required this.brand, required this.title, required this.body, this.imageUrl, this.endsAt, this.trailing});
  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (imageUrl != null)
            AspectRatio(aspectRatio: 16 / 9, child: Image.network(imageUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFFEDEDF5)))),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(brand, style: const TextStyle(color: kAccent, fontWeight: FontWeight.w600))),
                if (trailing != null) trailing!,
              ]),
              const SizedBox(height: 4),
              Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              if (body.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(body, style: const TextStyle(height: 1.6))),
              if (endsAt != null)
                Padding(padding: const EdgeInsets.only(top: 8), child: Text('ينتهي ${fmtDate(endsAt!)}', style: const TextStyle(color: Colors.black54, fontSize: 13))),
            ]),
          ),
        ]),
      );
}

String fmtDate(DateTime d) => '${d.year}/${d.month}/${d.day}';
String fmtDateTime(DateTime d) => '${fmtDate(d)} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
