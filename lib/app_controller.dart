import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'models/models.dart';
import 'services/circular_check_service.dart';
import 'services/backup_service.dart';
import 'services/drive_backup_service.dart';
import 'services/profile_store.dart';
import 'services/teletalk_service.dart';

export 'utils/bn.dart';

/// অ্যাপের মূল অবস্থা: প্রোফাইল, সার্কুলার, ট্র্যাকার, ডকুমেন্ট।
class AppController extends ChangeNotifier {
  final ProfileStore store = ProfileStore();
  late final TeletalkService teletalk = TeletalkService(store);

  List<ApplicantProfile> profiles = [];
  List<Circular> circulars = [];
  String? circularsNote;
  bool circularsOffline = false;
  DateTime? circularsCacheAt;
  bool circularsLoading = true;
  Set<String> applied = {};
  Set<String> savedCirculars = {};
  Map<String, Map<String, dynamic>> payments = {};
  List<DocumentEntry> documents = [];
  List<Map<String, dynamic>> manualApplications = [];
  bool circularNotifications = true;
  bool loaded = false;

  /// বিজ্ঞাপন চলবে কিনা। প্রোফাইল লোড শেষ না হওয়া পর্যন্ত বন্ধ
  /// (লোডের আগেই ad request গিয়ে মালিকের ফোনে বিজ্ঞাপন এসে
  /// যেতে পারে), আর Hanif Sarder-এর প্রোফাইল থাকলে পুরোপুরি বন্ধ।
  bool get adsEnabled =>
      loaded && !profiles.any((p) => p.isAdFreeOwnerProfile);

  ApplicantProfile get defaultProfile {
    for (final p in profiles) {
      if (p.isDefault) return p;
    }
    return profiles.isNotEmpty
        ? profiles.first
        : ApplicantProfile(id: 'p1', isDefault: true);
  }

  /// শুধু লোকাল ডেটা লোড করে — নেটওয়ার্কের জন্য অ্যাপ খোলা আটকায় না।
  /// সেভ করা সার্কুলার সঙ্গে সঙ্গে দেখায়, লাইভ সার্কুলার background-এ আসে।
  /// (আগে পুরো সার্কুলার নামা শেষ না হলে splash-এ spinner ঘুরতেই থাকত,
  /// ধীর নেটে সেটা অনেক মিনিট — build 85-এ ফোনে আটকে গিয়েছিল।)
  Future<void> load() async {
    profiles = await store.loadProfiles();
    applied = await store.loadApplied();
    savedCirculars = await store.loadSavedCirculars();
    payments = await store.loadPayments();
    documents = await store.loadDocuments();
    await _migrateLegacyPhotoSignature();
    manualApplications = await store.loadManualApplications();
    circularNotifications = await store.circularNotificationsEnabled();
    circulars = (await store.loadCircularsCache())
        .where((c) => !c.isExpired)
        .toList();
    circularsCacheAt = await store.circularsCacheAt();
    loaded = true;
    notifyListeners();
    unawaited(_applyFeeSuccess());
    unawaited(refreshCirculars());
  }

  /// ফি সফল হওয়ার SMS এলে পদটি নিজে থেকে Applied হয়ে যায়,
  /// User ID ও Password ট্র্যাকারে সেভ হয়।
  Future<void> _applyFeeSuccess() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('fee_success_json');
      if (raw == null) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      var designationId = prefs.getString('pending_fee_designation');
      // pending না থাকলে User ID মিলিয়ে খুঁজি (হাতে ফি দিলেও কাজ করবে)।
      if (designationId == null || !payments.containsKey(designationId)) {
        for (final e in payments.entries) {
          if (e.value['userId']?.toString() == data['userId']?.toString()) {
            designationId = e.key;
            break;
          }
        }
      }
      if (designationId == null) {
        // হাতে যোগ করা আবেদনের সাথে মিললে সেটাই Paid হবে।
        var changed = false;
        manualApplications = [
          for (final m in manualApplications)
            if (m['userId']?.toString() == data['userId']?.toString())
              (changed = true,
                  {...m, 'password': data['password'], 'paid': true}).$2
            else
              m,
        ];
        if (changed) {
          await store.saveManualApplications(manualApplications);
          notifyListeners();
          await prefs.remove('fee_success_json');
        }
        return;
      }
      final existing = payments[designationId] ?? {};
      await savePayment(designationId, {
        ...existing,
        'userId': data['userId'],
        'password': data['password'],
        'paid': true,
      });
      await setApplied(designationId, true);
      await prefs.remove('fee_success_json');
      await prefs.remove('pending_fee_designation');
      await prefs.remove('pending_fee_keyword');
    } catch (_) {}
  }

  Future<void> setCircularNotifications(bool value) async {
    circularNotifications = value;
    await store.setCircularNotificationsEnabled(value);
    notifyListeners();
  }

  Future<void> refreshCirculars() async {
    circularsLoading = true;
    notifyListeners();
    try {
      final result = await teletalk.loadCirculars();
      circulars = result.circulars;
      circularsNote = result.note;
      circularsOffline = result.offline;
      circularsCacheAt = result.cacheAt;
      circularsLoading = false;
      notifyListeners();
      unawaited(_backfillCircularSnapshots());
      if (result.note == null) {
        // লাইভ ডেটা এসেছে — নতুন সার্কুলার থাকলে নোটিফিকেশনও যাবে,
        // নইলে "দেখা" হয়ে গিয়ে পরে আর খবর পাওয়া যেত না।
        // নোটিফিকেশন ধাপ ব্যর্থ হলেও অ্যাপ আটকাবে না।
        try {
          await CircularCheckService()
              .processFetched(result.circulars, notify: true);
        } catch (_) {}
      }
    } catch (_) {
      circularsLoading = false;
      notifyListeners();
    }
  }


  /// আগের আবেদনগুলোর snapshot-এ সার্কুলারের তথ্য না থাকলে,
  /// সার্কুলার এখনো তালিকায় থাকা অবস্থায় পূরণ করে সেভ রাখে।
  Future<void> _backfillCircularSnapshots() async {
    var changed = false;
    for (final circular in circulars) {
      for (final d in circular.designations) {
        if (!applied.contains(d.id)) continue;
        final existing = payments[d.id] ?? {};
        if (existing['circularPosts'] != null &&
            existing['primaryId'] != null) {
          continue;
        }
        payments = {
          ...payments,
          d.id: {
            ...existing,
            'org': circular.org,
            'post': d.title,
            'applyUrl': d.applyUrl,
            'deadline': circular.deadline?.toIso8601String(),
            'circularId': circular.id,
            'vacancy': d.vacancy,
            'totalVacancy': circular.totalVacancy,
            'detailsUrl': d.detailsUrl,
            'primaryId': d.primaryId,
            'circularPosts': [
              for (final x in circular.designations)
                {'title': x.title, 'vacancy': x.vacancy},
            ],
          },
        };
        changed = true;
      }
    }
    if (changed) {
      await store.savePayments(payments);
      notifyListeners();
    }
  }

  Future<void> saveProfiles() async {
    await store.saveProfiles(profiles);
    notifyListeners();
  }

  Future<void> setDefaultProfile(String id) async {
    for (final p in profiles) {
      p.isDefault = p.id == id;
    }
    await saveProfiles();
  }

  /// পুরনো সংস্করণে ছবি/স্বাক্ষর ছিল global ডকুমেন্ট তালিকায়, সব
  /// প্রোফাইলে একইটা দেখাত। কোনো প্রোফাইলের নিজের ছবি/স্বাক্ষর
  /// সেভ না থাকলে পুরনো সর্বশেষ ছবি/স্বাক্ষর শুধু ডিফল্ট
  /// প্রোফাইলে বসিয়ে দিই — অন্য প্রোফাইলে যাবে না।
  Future<void> _migrateLegacyPhotoSignature() async {
    if (profiles.isEmpty) return;
    if (profiles.any(
        (p) => p.photoPath.isNotEmpty || p.signaturePath.isNotEmpty)) {
      return;
    }
    String? photo;
    String? sign;
    for (final d in documents.reversed) {
      if (d.path.isEmpty) continue;
      if (photo == null && d.type.contains('ছবি')) photo = d.path;
      if (sign == null && d.type.contains('স্বাক্ষর')) sign = d.path;
    }
    if (photo == null && sign == null) return;
    final target = defaultProfile;
    if (photo != null) target.photoPath = photo;
    if (sign != null) target.signaturePath = sign;
    await store.saveProfiles(profiles);
  }

  Future<ApplicantProfile> addProfile() async {
    final profile = ApplicantProfile(
      id: 'p${DateTime.now().millisecondsSinceEpoch}',
      profileName: 'প্রোফাইল ${profiles.length + 1}',
    );
    profiles.add(profile);
    await saveProfiles();
    return profile;
  }

  Future<void> deleteProfile(String id) async {
    if (profiles.length <= 1) return;
    profiles.removeWhere((p) => p.id == id);
    if (!profiles.any((p) => p.isDefault)) profiles.first.isDefault = true;
    await saveProfiles();
  }

  bool isApplied(String designationId) => applied.contains(designationId);

  bool isSavedCircular(String circularId) =>
      savedCirculars.contains(circularId);

  Future<void> setSavedCircular(String circularId, bool value) async {
    if (value) {
      savedCirculars.add(circularId);
    } else {
      savedCirculars.remove(circularId);
    }
    await store.saveSavedCirculars(savedCirculars);
    notifyListeners();
  }

  Map<String, dynamic>? paymentOf(String designationId) =>
      payments[designationId];

  Future<void> savePayment(
      String designationId, Map<String, dynamic> record) async {
    payments = {...payments, designationId: record};
    await store.savePayments(payments);
    notifyListeners();
  }

  Future<void> setApplied(String designationId, bool value) async {
    if (value) {
      applied.add(designationId);
      // সার্কুলার তালিকা থেকে সরে গেলেও ট্র্যাকারে যাতে থাকে, প্রতিষ্ঠান/পদ/
      // লিংকের snapshot পেমেন্ট রেকর্ডে সেভ রাখি (আগের তথ্য মুছবে না)।
      for (final circular in circulars) {
        for (final d in circular.designations) {
          if (d.id == designationId) {
            final existing = payments[designationId] ?? {};
            payments = {
              ...payments,
              designationId: {
                ...existing,
                // সার্কুলারের পুরো তথ্য snapshot: পরে সার্কুলার তালিকা
                // থেকে সরে গেলেও ট্র্যাকারে পদ/পদসংখ্যা/সার্কুলার দেখা যাবে।
                'org': circular.org,
                'post': d.title,
                'applyUrl': d.applyUrl,
                'deadline': circular.deadline?.toIso8601String(),
                'circularId': circular.id,
                'vacancy': d.vacancy,
                'totalVacancy': circular.totalVacancy,
                'detailsUrl': d.detailsUrl,
            'primaryId': d.primaryId,
                'circularPosts': [
                  for (final x in circular.designations)
                    {'title': x.title, 'vacancy': x.vacancy},
                ],
              },
            };
            await store.savePayments(payments);
          }
        }
      }
    } else {
      applied.remove(designationId);
    }
    await store.saveApplied(applied);
    notifyListeners();
  }

  /// ট্র্যাকার থেকে পুরোপুরি সরানো (ব্যবহারকারী নিশ্চিত করলেই)।
  Future<void> removeTrackerEntry(String designationId) async {
    applied.remove(designationId);
    payments = {...payments}..remove(designationId);
    await store.saveApplied(applied);
    await store.savePayments(payments);
    notifyListeners();
  }

  Future<void> addManualApplication(Map<String, dynamic> item) async {
    manualApplications = [...manualApplications, item];
    await store.saveManualApplications(manualApplications);
    notifyListeners();
  }

  Future<void> markManualPaid(String id) async {
    manualApplications = [
      for (final m in manualApplications)
        if (m['id'] == id) {...m, 'paid': true} else m,
    ];
    await store.saveManualApplications(manualApplications);
    notifyListeners();
  }

  /// হাতে যোগ করা আবেদনের তথ্য হালনাগাদ (যেমন ফি দেওয়ার পর
  /// Password ও paid অবস্থা বসানো)।
  Future<void> updateManualApplication(
      String id, Map<String, dynamic> fields) async {
    manualApplications = [
      for (final m in manualApplications)
        if (m['id'] == id) {...m, ...fields} else m,
    ];
    await store.saveManualApplications(manualApplications);
    notifyListeners();
  }

  Future<void> deleteManualApplication(String id) async {
    manualApplications =
        manualApplications.where((e) => e['id'] != id).toList();
    await store.saveManualApplications(manualApplications);
    notifyListeners();
  }

  Future<void> addDocument(DocumentEntry doc) async {
    documents = [...documents, doc];
    await store.saveDocuments(documents);
    notifyListeners();
  }

  /// ব্যাকআপ ফাইল বানানো (ট্র্যাকার, User ID/Password, প্রোফাইলসহ)।
  Future<File> exportBackup() => BackupService(store).exportToFile();

  Future<AutoBackupFrequency> autoBackupFrequency() async =>
      AutoBackupFrequency.fromStorage(await store.autoBackupFrequency());

  Future<DateTime?> lastAutoBackupAt() => store.lastAutoBackupAt();

  Future<({DateTime? at, String? result})> autoBackupAttempt() =>
      store.autoBackupAttempt();

  Future<File?> latestAutoBackup() =>
      BackupService(store).latestAutoBackup();

  /// অটো ব্যাকআপের ব্যবধান বদলানো। চালু করলেই প্রথম ব্যাকআপটা
  /// সাথে সাথে নেওয়া হয়, যাতে ব্যবহারকারী দেখতে পান কাজ হচ্ছে।
  Future<File?> setAutoBackupFrequency(AutoBackupFrequency freq) async {
    await store.setAutoBackupFrequency(freq.storageValue);
    File? first;
    if (freq.interval != null) {
      first = await BackupService(store).createAutoBackup();
    }
    return first;
  }

  /// ব্যাকআপ ফাইল থেকে ফেরত আনা (additive — বিদ্যমান ডেটা মুছে না)।
  Future<({int applications, int profiles})> importBackup(
      File file) async {
    final result = await BackupService(store).importFromFile(file);
    profiles = await store.loadProfiles();
    applied = await store.loadApplied();
    savedCirculars = await store.loadSavedCirculars();
    payments = await store.loadPayments();
    documents = await store.loadDocuments();
    manualApplications = await store.loadManualApplications();
    notifyListeners();
    return result;
  }

  // ---- Google Drive ব্যাকআপ (ব্যবহারকারীর নিজের অ্যাকাউন্টে) ----

  Future<String?> driveAccountEmail() => store.driveAccountEmail();

  Future<DateTime?> lastDriveBackupAt() => store.lastDriveBackupAt();

  Future<({DateTime? at, String? result})> driveBackupAttempt() =>
      store.driveBackupAttempt();

  Future<bool> driveAutoBackupEnabled() => store.driveAutoBackupEnabled();

  Future<void> setDriveAutoBackupEnabled(bool value) =>
      store.setDriveAutoBackupEnabled(value);

  Future<int> driveAutoBackupIntervalDays() =>
      store.driveAutoBackupIntervalDays();

  Future<void> setDriveAutoBackupIntervalDays(int days) =>
      store.setDriveAutoBackupIntervalDays(days);

  /// Google অ্যাকাউন্ট বেছে এখনই Drive-এ ব্যাকআপ।
  Future<DateTime> driveBackupNow() =>
      DriveBackupService(store).backupNow();

  /// Drive থেকে ব্যাকআপ ফেরত আনা ও পর্দার ডেটা নতুন করে লোড।
  Future<({int applications, int profiles})> driveRestore() async {
    final result = await DriveBackupService(store).restore();
    profiles = await store.loadProfiles();
    applied = await store.loadApplied();
    savedCirculars = await store.loadSavedCirculars();
    payments = await store.loadPayments();
    documents = await store.loadDocuments();
    manualApplications = await store.loadManualApplications();
    notifyListeners();
    return result;
  }

  Future<void> driveSignOut() => DriveBackupService(store).signOut();

  Future<void> deleteDocument(String id) async {
    // অ্যাপের private জায়গায় রাখা কপি (যেমন NID ছবি) মুছে দিই,
    // যাতে মুছে ফেলার পরও ছবি ফোনে পড়ে না থাকে।
    for (final d in documents.where((d) => d.id == id)) {
      try {
        final f = File(d.path);
        if (d.path.contains('nid_') && await f.exists()) await f.delete();
      } catch (_) {}
    }
    final removedPaths =
        documents.where((d) => d.id == id).map((d) => d.path).toSet();
    documents = documents.where((d) => d.id != id).toList();
    await store.saveDocuments(documents);
    var changed = false;
    for (final p in profiles) {
      if (removedPaths.contains(p.photoPath)) {
        p.photoPath = '';
        changed = true;
      }
      if (removedPaths.contains(p.signaturePath)) {
        p.signaturePath = '';
        changed = true;
      }
    }
    if (changed) await store.saveProfiles(profiles);
    notifyListeners();
  }
}
