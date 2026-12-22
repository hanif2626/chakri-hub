import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../app_controller.dart';
import '../models/models.dart';
import '../services/nid_ocr_service.dart';

class DocumentsScreen extends StatefulWidget {
  final AppController controller;
  const DocumentsScreen({super.key, required this.controller});

  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  bool _scanning = false;

  AppController get controller => widget.controller;

  Future<void> _addDocument(BuildContext context) async {
    String type = DocumentEntry.types.first;
    final result = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('ডকুমেন্ট যোগ করুন'),
          content: DropdownButtonFormField<String>(
            value: type,
            decoration: const InputDecoration(labelText: 'ধরন'),
            items: DocumentEntry.types
                .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                .toList(),
            onChanged: (v) => setState(() => type = v ?? type),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('বাদ দিন')),
            FilledButton(
                onPressed: () => Navigator.pop(context, type),
                child: const Text('ফাইল বাছুন')),
          ],
        ),
      ),
    );
    if (result == null) return;
    if (result == 'NID') {
      await _scanNid();
      return;
    }
    final picked = await FilePicker.platform.pickFiles();
    final file = picked?.files.single;
    if (file == null) return;
    final isPhotoSign =
        result.contains('ছবি') || result.contains('স্বাক্ষর');
    await controller.addDocument(DocumentEntry(
      id: 'doc${DateTime.now().millisecondsSinceEpoch}',
      type: result,
      name: file.name,
      path: file.path ?? '',
      // ডকুমেন্ট পর্দা থেকে ছবি/স্বাক্ষর দিলে সেটা ডিফল্ট
      // প্রোফাইলের — অন্য প্রোফাইলে যাবে না।
      profileId: isPhotoSign ? controller.defaultProfile.id : '',
    ));
    if (isPhotoSign && (file.path ?? '').isNotEmpty) {
      final profile = controller.defaultProfile;
      if (result.contains('স্বাক্ষর')) {
        profile.signaturePath = file.path!;
      } else {
        profile.photoPath = file.path!;
      }
      await controller.saveProfiles();
    }
  }

  /// NID কার্ডের ছবি বেছে ফোনের ভেতরেই scan করা হয় — ছবি বা তথ্য
  /// কোনো সার্ভারে যায় না। ছবির কপি অ্যাপের নিজের private জায়গায়
  /// থাকে, backup ফাইলেও NID ছবি যায় না।
  Future<void> _scanNid({String? existingPath}) async {
    String? path = existingPath;
    String name = 'NID কার্ড';
    if (path == null) {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
      );
      final file = picked?.files.single;
      if (file == null || file.path == null) return;
      name = file.name;
      // অ্যাপের private জায়গায় কপি — গ্যালারির আসল পথের ওপর নির্ভর নয়,
      // অন্য অ্যাপ এই কপি দেখতে পারে না।
      try {
        final dir = await getApplicationDocumentsDirectory();
        final ext = name.contains('.') ? name.split('.').last : 'jpg';
        final dest = File(
            '${dir.path}/nid_${DateTime.now().millisecondsSinceEpoch}.$ext');
        await File(file.path!).copy(dest.path);
        path = dest.path;
      } catch (_) {
        path = file.path;
      }
    }
    if (!mounted || path == null) return;
    final imagePath = path;
    setState(() => _scanning = true);
    Map<String, String> scanned = {};
    String? error;
    try {
      scanned = await NidOcrService.scanImage(imagePath);
    } catch (e) {
      error = 'ছবি পড়া যায়নি। পরিষ্কার, সোজা ছবি দিয়ে আবার চেষ্টা করুন।';
    }
    if (!mounted) return;
    setState(() => _scanning = false);

    // ডকুমেন্ট হিসেবে রাখি (আগে থেকে থাকলে নতুন করে যোগ নয়)।
    final already = controller.documents.any((d) => d.path == imagePath);
    if (!already) {
      await controller.addDocument(DocumentEntry(
        id: 'doc${DateTime.now().millisecondsSinceEpoch}',
        type: 'NID',
        name: name,
        path: imagePath,
      ));
    }
    if (!mounted) return;
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), behavior: SnackBarBehavior.floating),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => NidReviewScreen(
          controller: controller,
          imagePath: imagePath,
          scanned: scanned,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ডকুমেন্ট')),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.badge_outlined),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'NID কার্ড থেকে প্রোফাইল ভরুন',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'NID কার্ডের ছবি দিলে নাম (ইংরেজি), জন্মতারিখ আর NID নম্বর '
                        'নিজে থেকে পড়ে প্রোফাইলে বসানোর জন্য দেখাবে। '
                        'Scan ফোনের ভেতরেই হয় — ছবি বা তথ্য কোনো সার্ভারে যায় না। '
                        'বাংলা নাম/পিতা/মাতার নাম পরের পর্দায় নিজে লিখে নিতে হবে।',
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _scanning ? null : () => _scanNid(),
                        icon: _scanning
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.document_scanner_outlined),
                        label: Text(_scanning
                            ? 'ছবি পড়া হচ্ছে…'
                            : 'NID কার্ডের ছবি বাছুন'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (controller.documents.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'এখনো কোনো ডকুমেন্ট নেই।\nছবি, স্বাক্ষর, NID ও সার্টিফিকেট এখানে রাখুন — আবেদনের সময় কাজে লাগবে।',
                    textAlign: TextAlign.center,
                  ),
                )
              else
                for (final doc in controller.documents)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.description),
                      title: Text(doc.type),
                      subtitle: Text(doc.name),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (doc.type == 'NID' && doc.path.isNotEmpty)
                            IconButton(
                              icon: const Icon(Icons.document_scanner_outlined),
                              tooltip: 'আবার scan করে প্রোফাইলে বসান',
                              onPressed: _scanning
                                  ? null
                                  : () => _scanNid(existingPath: doc.path),
                            ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => controller.deleteDocument(doc.id),
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addDocument(context),
        icon: const Icon(Icons.add),
        label: const Text('যোগ করুন'),
      ),
    );
  }
}

/// Scan-এর ফল যাচাই করে প্রোফাইলে বসানোর পর্দা। ভুল পড়লে এখানেই
/// ঠিক করা যায়; আগের তথ্যের সঙ্গে না মিললে সেই ঘর নিজে থেকে বসে না,
/// টিক দিলে তবেই বদলায়।
class NidReviewScreen extends StatefulWidget {
  final AppController controller;
  final String imagePath;
  final Map<String, String> scanned;
  const NidReviewScreen({
    super.key,
    required this.controller,
    required this.imagePath,
    required this.scanned,
  });

  @override
  State<NidReviewScreen> createState() => _NidReviewScreenState();
}

class _NidReviewScreenState extends State<NidReviewScreen> {
  static const _keys = [
    'nameEn', 'nameBn', 'fatherBn', 'motherBn', 'dob', 'nid',
  ];

  late ApplicantProfile _profile;
  final Map<String, TextEditingController> _text = {};
  final Map<String, bool> _apply = {};

  @override
  void initState() {
    super.initState();
    _profile = widget.controller.defaultProfile;
    _fill();
  }

  void _fill() {
    for (final key in _keys) {
      final scannedValue = widget.scanned[key] ?? '';
      final current = _profile.get(key);
      _text[key]?.dispose();
      _text[key] = TextEditingController(
          text: scannedValue.isNotEmpty ? scannedValue : current);
      // ফাঁকা ঘরে নিজে থেকে বসবে; আগের তথ্যের সঙ্গে না মিললে
      // ব্যবহারকারী টিক দিলে তবেই বদলাবে।
      _apply[key] = scannedValue.isNotEmpty &&
          (current.isEmpty || current == scannedValue);
    }
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _label(String key) {
    for (final f in ApplicantProfile.fields) {
      if (f.key == key) return f.label;
    }
    return key;
  }

  Future<void> _save() async {
    var applied = 0;
    for (final key in _keys) {
      final value = _text[key]!.text.trim();
      if (_apply[key] == true && value.isNotEmpty) {
        _profile.set(key, value);
        applied++;
      }
    }
    if (applied > 0) {
      _profile.set('nidHas', _profile.has('nid') ? 'Yes' : _profile.get('nidHas'));
      await widget.controller.saveProfiles();
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(applied > 0
            ? '$appliedটি তথ্য প্রোফাইলে বসেছে ✅'
            : 'কোনো তথ্য বসানো হয়নি'),
        behavior: SnackBarBehavior.floating,
      ),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final found = widget.scanned.length;
    return Scaffold(
      appBar: AppBar(title: const Text('NID থেকে পাওয়া তথ্য')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.file(File(widget.imagePath), fit: BoxFit.contain),
          ),
          const SizedBox(height: 12),
          Text(
            found > 0
                ? 'ছবি থেকে $foundটি তথ্য পড়া গেছে। প্রতিটা মিলিয়ে দেখুন — '
                    'ভুল থাকলে এখানেই ঠিক করুন। টিক দেওয়া ঘরগুলোই প্রোফাইলে বসবে।'
                : 'ছবি থেকে তথ্য পড়া যায়নি। পরিষ্কার, সোজা, আলোতে তোলা ছবি '
                    'দিয়ে আবার চেষ্টা করুন, অথবা নিচে নিজে লিখে বসান।',
          ),
          const SizedBox(height: 8),
          const Text(
            'বাংলা নাম/পিতা/মাতার নাম scan-এ আসে না — কার্ড দেখে নিজে লিখুন।',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 16),
          if (widget.controller.profiles.length > 1)
            DropdownButtonFormField<ApplicantProfile>(
              value: _profile,
              decoration: const InputDecoration(labelText: 'কোন প্রোফাইলে বসবে'),
              items: widget.controller.profiles
                  .map((p) => DropdownMenuItem(
                      value: p, child: Text(p.profileName)))
                  .toList(),
              onChanged: (p) {
                if (p == null) return;
                setState(() {
                  _profile = p;
                  _fill();
                });
              },
            ),
          const SizedBox(height: 8),
          for (final key in _keys) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  value: _apply[key] ?? false,
                  onChanged: (v) => setState(() => _apply[key] = v ?? false),
                ),
                Expanded(
                  child: TextField(
                    controller: _text[key],
                    decoration: InputDecoration(
                      labelText: _label(key),
                      helperText: _profile.has(key) &&
                              _profile.get(key) != _text[key]!.text.trim()
                          ? 'প্রোফাইলে এখন আছে: ${_profile.get(key)}'
                          : null,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check),
            label: const Text('প্রোফাইলে বসান'),
          ),
          const SizedBox(height: 8),
          const Text(
            'ছবি ও তথ্য এই ফোনেই থাকে, কোনো সার্ভারে যায় না। '
            'NID ছবি backup ফাইলেও যাবে না।',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
