import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mok_shared/mok_shared.dart';

import '../main.dart';

class AddReceiptScreen extends StatefulWidget {
  const AddReceiptScreen({super.key});
  @override
  State<AddReceiptScreen> createState() => _AddReceiptScreenState();
}

class _AddReceiptScreenState extends State<AddReceiptScreen> {
  late Future<List<Brand>> _brands = api.brands();
  final _amount = TextEditingController(), _no = TextEditingController();
  String? _shop;
  Uint8List? _photo;
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    _no.dispose();
    super.dispose();
  }

  Future<void> _shoot(ImageSource src) async {
    final x = await ImagePicker().pickImage(source: src, maxWidth: 1600, maxHeight: 1600, imageQuality: 70);
    if (x == null) return;
    final b = await x.readAsBytes();
    if (b.length > kMaxPhotoBytes) {
      if (mounted) showMsg(context, 'الصورة كبيرة، صوّرها من قريب مرة ثانية');
      return;
    }
    setState(() => _photo = b);
  }

  Future<void> _submit() async {
    final amount = parseAmount(_amount.text);
    final err = validateReceipt(shopId: _shop, amount: amount, receiptNo: _no.text, hasPhoto: _photo != null);
    if (err != null) return showMsg(context, err);
    setState(() => _busy = true);
    try {
      final r = await api.submitReceipt(shopId: _shop!, amount: amount!, receiptNo: _no.text, jpeg: _photo!);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          icon: const Icon(Icons.check_circle, color: kOk, size: 48),
          title: const Text('انرسل الوصل'),
          content: Text('راح تنضاف ${fmtNum(r.expectedPoints)} نقطة بعد ما يأكد المحل الوصل.'),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), style: FilledButton.styleFrom(minimumSize: const Size(96, 44)), child: const Text('تمام'))],
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) showMsg(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('صوّر وصل')),
        body: Loader<List<Brand>>(
          future: _brands,
          onRetry: () => setState(() => _brands = api.brands()),
          builder: (brands) => ListView(padding: const EdgeInsets.all(16), children: [
            GestureDetector(
              onTap: () => _shoot(ImageSource.camera),
              child: Container(
                height: 220,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.black12)),
                clipBehavior: Clip.antiAlias,
                child: _photo == null
                    ? const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(Icons.photo_camera_outlined, size: 48, color: kAccent),
                        SizedBox(height: 8),
                        Text('اضغط وصوّر الوصل كامل وواضح'),
                      ])
                    : Image.memory(_photo!, fit: BoxFit.cover),
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(onPressed: () => _shoot(ImageSource.gallery), icon: const Icon(Icons.photo_library_outlined), label: const Text('من المعرض')),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _shop,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'المحل', prefixIcon: Icon(Icons.storefront)),
              items: [for (final b in brands) DropdownMenuItem(value: b.id, child: Text(b.name))],
              onChanged: (v) => setState(() => _shop = v),
            ),
            if (brands.isEmpty) const Padding(padding: EdgeInsets.only(top: 8), child: Text('ماكو محلات مفعّلة بالنقاط بعد', style: TextStyle(color: Colors.black54))),
            const SizedBox(height: 14),
            TextField(
              controller: _amount,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'مبلغ الوصل (دينار)', prefixIcon: Icon(Icons.payments_outlined)),
              onChanged: (_) => setState(() {}),
            ),
            if ((parseAmount(_amount.text) ?? 0) >= 1000)
              Padding(
                padding: const EdgeInsets.only(top: 6, right: 4),
                child: Text('تاخذ ${fmtNum((parseAmount(_amount.text) ?? 0) ~/ 1000)} نقطة', style: const TextStyle(color: kAccent)),
              ),
            const SizedBox(height: 14),
            TextField(controller: _no, decoration: const InputDecoration(labelText: 'رقم الوصل', prefixIcon: Icon(Icons.tag))),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('إرسال'),
            ),
            const SizedBox(height: 8),
            const Text('المحل يراجع الوصل ويأكده. ممكن يعدّل المبلغ إذا ما يطابق الوصل.', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54, fontSize: 13)),
          ]),
        ),
      );
}
