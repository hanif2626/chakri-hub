import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/models.dart';
import 'profile_store.dart';

/// আবেদনের তথ্যের ব্যাকআপ: প্রোফাইল, ট্র্যাকার (User ID/Passwordসহ),
/// হাতে যোগ করা আবেদন, সেভ করা সার্কুলার ও ডকুমেন্ট।
///
/// দুই স্তরের নিরাপত্তা:
/// ১) Android Auto Backup (Google Drive) — আনইনস্টল করে একই Google
///    অ্যাকাউন্টে আবার ইনস্টল করলে ডেটা নিজে ফিরে আসে।
/// ২) এই ফাইল এক্সপোর্ট/ইমপোর্ট — ব্যবহারকারী নিজে ফাইলটা রেখে দিলে
///    যেকোনো ফোনে ফেরত আনা যায়। ফাইলে User ID/Password থাকে, তাই
///    শেয়ার করার আগে সতর্কবার্তা দেখানো হয়।
class BackupService {
  final ProfileStore store;
  BackupService(this.store);

  static const _magic = 'jobhub-backup-v1';

  Future<File> exportToFile() async {
    final profiles = await store.loadProfiles();
    final applied = await store.loadApplied();
    final saved = await store.loadSavedCirculars();
    final payments = await store.loadPayments();
    final manual = await store.loadManualApplications();
    final docs = await store.loadDocuments();

    final docItems = <Map<String, dynamic>>[];
    for (final d in docs) {
      // NID কার্ডের ছবি backup ফাইলে যাবে না — সবচেয়ে সংবেদনশীল
      // ডকুমেন্ট, ফাইল শেয়ার হয়ে গেলে ক্ষতি। প্রোফাইলের তথ্য যাবে।
      if (d.type == 'NID') continue;
      final item = d.toJson();
      try {
        final f = File(d.path);
        if (await f.exists() && await f.length() < 5 * 1024 * 1024) {
          item['fileBase64'] = base64Encode(await f.readAsBytes());
          item['fileName'] = d.path.split('/').last;
        }
      } catch (_) {}
      docItems.add(item);
    }

    final data = {
      'magic': _magic,
      'exportedAt': DateTime.now().toIso8601String(),
      'profiles': profiles.map((p) => p.toJson()).toList(),
      'applied': applied.toList(),
      'savedCirculars': saved.toList(),
      'payments': payments,
      'manualApplications': manual,
      'documents': docItems,
    };
    final dir = await getTemporaryDirectory();
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(RegExp(r'[^0-9]'), '')
        .substring(0, 12);
    final file = File('${dir.path}/jobhub-backup-$stamp.json');
    await file.writeAsString(jsonEncode(data));
    return file;
  }

  /// ব্যাকআপ ফাইল থেকে ডেটা ফেরত আনা। বিদ্যমান ডেটা মুছে না —
  /// যোগ হয় (additive): একই জিনিস থাকলে ফোনেরটাই থাকে।
  /// ফেরত দেয় কয়টি আবেদন ফিরল তার হিসাব।
  Future<({int applications, int profiles})> importFromFile(
      File file) async {
    final raw = await file.readAsString();
    final data = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    if (data['magic'] != _magic) {
      throw const FormatException('এটি Job Hub ব্যাকআপ ফাইল নয়');
    }

    // প্রোফাইল: ফোনে প্রায় ফাঁকা প্রোফাইল থাকলে ব্যাকআপেরটা বসে,
    // নইলে শুধু নতুন প্রোফাইল যোগ হয়।
    final current = await store.loadProfiles();
    final incoming = <ApplicantProfile>[];
    for (final e in (data['profiles'] as List? ?? [])) {
      try {
        incoming.add(ApplicantProfile.fromJson(
            Map<String, dynamic>.from(e as Map)));
      } catch (_) {}
    }
    final currentEmpty =
        current.every((p) => p.get('nameEn').trim().isEmpty && p.get('mobile').trim().isEmpty);
    List<ApplicantProfile> mergedProfiles;
    if (currentEmpty && incoming.isNotEmpty) {
      mergedProfiles = incoming;
    } else {
      final ids = current.map((p) => p.id).toSet();
      mergedProfiles = [
        ...current,
        ...incoming.where((p) => !ids.contains(p.id)),
      ];
    }
    if (!mergedProfiles.any((p) => p.isDefault) &&
        mergedProfiles.isNotEmpty) {
      mergedProfiles.first.isDefault = true;
    }
    await store.saveProfiles(mergedProfiles);

    final applied = await store.loadApplied();
    applied.addAll(
        (data['applied'] as List? ?? []).map((e) => e.toString()));
    await store.saveApplied(applied);

    final saved = await store.loadSavedCirculars();
    saved.addAll(
        (data['savedCirculars'] as List? ?? []).map((e) => e.toString()));
    await store.saveSavedCirculars(saved);

    final payments = await store.loadPayments();
    final inPayments = data['payments'];
    if (inPayments is Map) {
      for (final e in inPayments.entries) {
        payments.putIfAbsent(e.key.toString(),
            () => Map<String, dynamic>.from(e.value as Map));
      }
    }
    await store.savePayments(payments);

    final manual = await store.loadManualApplications();
    final manualIds = manual.map((m) => m['id']?.toString()).toSet();
    for (final e in (data['manualApplications'] as List? ?? [])) {
      final m = Map<String, dynamic>.from(e as Map);
      if (!manualIds.contains(m['id']?.toString())) manual.add(m);
    }
    await store.saveManualApplications(manual);

    // ডকুমেন্ট: ফাইলসহ থাকলে অ্যাপের ফোল্ডারে আবার লিখে দিই।
    final docs = await store.loadDocuments();
    final docIds = docs.map((d) => d.id).toSet();
    final docsDir = await getApplicationDocumentsDirectory();
    for (final e in (data['documents'] as List? ?? [])) {
      final m = Map<String, dynamic>.from(e as Map);
      final id = m['id']?.toString() ?? '';
      if (id.isEmpty || docIds.contains(id)) continue;
      var path = '';
      final b64 = m['fileBase64']?.toString();
      if (b64 != null && b64.isNotEmpty) {
        try {
          final name = m['fileName']?.toString() ?? 'doc-$id';
          final f = File('${docsDir.path}/backup-$id-$name');
          await f.writeAsBytes(base64Decode(b64));
          path = f.path;
        } catch (_) {}
      }
      if (path.isNotEmpty) {
        docs.add(DocumentEntry(
          id: id,
          type: m['type']?.toString() ?? 'অন্যান্য',
          name: m['name']?.toString() ?? '',
          path: path,
          profileId: m['profileId']?.toString() ?? '',
        ));
      }
    }
    await store.saveDocuments(docs);

    // প্রোফাইলের ছবি/স্বাক্ষরের পুরনো পথ এই ফোনে নাও থাকতে পারে —
    // ফিরিয়ে আনা ডকুমেন্টের নতুন পথে মিলিয়ে দিই, প্রোফাইল
    // অনুযায়ীই (অন্য প্রোফাইলের ছবি বসবে না)।
    var profilesChanged = false;
    for (final profile in mergedProfiles) {
      for (final d in docs) {
        final isPhoto = d.type.contains('ছবি');
        final isSign = d.type.contains('স্বাক্ষর');
        if (!isPhoto && !isSign) continue;
        final sameProfile =
            d.profileId.isEmpty || d.profileId == profile.id;
        if (!sameProfile) continue;
        final current = isSign ? profile.signaturePath : profile.photoPath;
        final sameFile = current.isNotEmpty &&
            current.split('/').last == d.path.split('/').last;
        if ((current.isEmpty && d.profileId == profile.id) || sameFile) {
          if (isSign) {
            profile.signaturePath = d.path;
          } else {
            profile.photoPath = d.path;
          }
          profilesChanged = true;
        }
      }
    }
    if (profilesChanged) await store.saveProfiles(mergedProfiles);

    return (
      applications: applied.length + manual.length,
      profiles: mergedProfiles.length,
    );
  }
}
