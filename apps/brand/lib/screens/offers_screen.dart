import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mok_shared/mok_shared.dart';

import '../main.dart';

class OffersScreen extends StatefulWidget {
  const OffersScreen({super.key});
  @override
  State<OffersScreen> createState() => _OffersScreenState();
}

class _OffersScreenState extends State<OffersScreen> {
  late Future<List<Post>> _f = api.posts();
  void _reload() => setState(() => _f = api.posts());

  Future<void> _edit([Post? p]) async {
    final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => EditOfferScreen(post: p)));
    if (ok == true) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.add), label: const Text('عرض جديد')),
        body: Loader<List<Post>>(
          future: _f,
          onRetry: _reload,
          builder: (items) => RefreshIndicator(
            onRefresh: () async => _reload(),
            child: items.isEmpty
                ? ListView(children: const [EmptyNote('ما نشرت عروض بعد. العروض تطلع لكل زبائن المول.', icon: Icons.local_offer_outlined)])
                : ListView(padding: const EdgeInsets.only(bottom: 88), children: [
                    for (final p in items)
                      PostCard(
                        brand: p.endsAt != null && p.endsAt!.isBefore(DateTime.now()) ? 'منتهي' : 'فعّال',
                        title: p.title,
                        body: p.body,
                        imageUrl: p.imageUrl,
                        endsAt: p.endsAt,
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) async {
                            if (v == 'edit') return _edit(p);
                            if (await confirmDialog(context, 'حذف العرض', 'تريد تحذف «${p.title}»؟', ok: 'حذف')) {
                              try {
                                await api.deletePost(p.id);
                                _reload();
                              } catch (e) {
                                if (context.mounted) showMsg(context, e);
                              }
                            }
                          },
                          itemBuilder: (_) => const [PopupMenuItem(value: 'edit', child: Text('تعديل')), PopupMenuItem(value: 'del', child: Text('حذف'))],
                        ),
                      ),
                  ]),
          ),
        ),
      );
}

class EditOfferScreen extends StatefulWidget {
  final Post? post;
  const EditOfferScreen({super.key, this.post});
  @override
  State<EditOfferScreen> createState() => _EditOfferScreenState();
}

class _EditOfferScreenState extends State<EditOfferScreen> {
  late final _title = TextEditingController(text: widget.post?.title ?? '');
  late final _body = TextEditingController(text: widget.post?.body ?? '');
  late DateTime? _ends = widget.post?.endsAt;
  Uint8List? _img;
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, maxHeight: 1600, imageQuality: 75);
    if (x == null) return;
    final b = await x.readAsBytes();
    if (b.length > kMaxPhotoBytes) {
      if (mounted) showMsg(context, 'الصورة كبيرة');
      return;
    }
    setState(() => _img = b);
  }

  Future<void> _date() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, firstDate: now, lastDate: now.add(const Duration(days: 365)), initialDate: _ends ?? now.add(const Duration(days: 7)));
    if (d != null) setState(() => _ends = DateTime(d.year, d.month, d.day, 23, 59));
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) return showMsg(context, 'اكتب عنوان');
    setState(() => _busy = true);
    try {
      await api.savePost(id: widget.post?.id, title: _title.text.trim(), body: _body.text.trim(), endsAt: _ends, jpeg: _img);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showMsg(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.post == null ? 'عرض جديد' : 'تعديل العرض')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          GestureDetector(
            onTap: _pick,
            child: Container(
              height: 180,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.black12)),
              child: _img != null
                  ? Image.memory(_img!, fit: BoxFit.cover)
                  : widget.post?.imageUrl != null
                      ? Image.network(widget.post!.imageUrl!, fit: BoxFit.cover)
                      : const Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.add_photo_alternate_outlined, size: 44, color: kAccent), Text('صورة العرض')]),
            ),
          ),
          const SizedBox(height: 14),
          TextField(controller: _title, decoration: const InputDecoration(labelText: 'العنوان (مثلاً: خصم 30% على الأحذية)')),
          const SizedBox(height: 14),
          TextField(controller: _body, maxLines: 4, decoration: const InputDecoration(labelText: 'التفاصيل')),
          const SizedBox(height: 14),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event),
            title: Text(_ends == null ? 'بدون تاريخ انتهاء' : 'ينتهي ${fmtDate(_ends!)}'),
            trailing: _ends == null ? null : IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _ends = null)),
            onTap: _date,
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : _save, child: _busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('نشر')),
        ]),
      );
}
