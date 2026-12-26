import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';

/// লোকাল স্টোরেজ: প্রোফাইল, আবেদন-ট্র্যাকার, ডকুমেন্ট ও সেটআপ ফ্ল্যাগ।
class ProfileStore {
  static const _profilesKey = 'profiles_v2';
  static const _appliedKey = 'applied_v2';
  static const _documentsKey = 'documents_v1';
  static const _setupDoneKey = 'setup_done_v1';
  static const _circularsCacheKey = 'circulars_cache_v1';
  static const _circularsCacheAtKey = 'circulars_cache_at_v1';
  static const _seenDesignationsKey = 'seen_designation_ids_v1';
  static const _seenInitializedKey = 'seen_initialized_v1';
  static const _circularNotificationsKey = 'circular_notifications_v1';
  static const _lastCircularTotalKey = 'last_circular_total_v1';
  static const _lastFullCheckAtKey = 'last_full_circular_check_at_v1';
  static const _lastBackgroundCheckAtKey = 'last_background_check_at_v1';
  static const _batteryPromptAtKey = 'battery_prompt_at_v1';
  static const _paymentsKey = 'payments_v1';
  static const _savedCircularsKey = 'saved_circulars_v1';
  static const _manualApplicationsKey = 'manual_applications_v1';
  static const _autoBackupFrequencyKey = 'auto_backup_frequency_v1';
  static const _lastAutoBackupAtKey = 'last_auto_backup_at_v1';
  static const _policyAcceptedVersionKey = 'policy_accepted_version_v1';
  static const _driveAccountEmailKey = 'drive_account_email_v1';
  static const _lastDriveBackupAtKey = 'last_drive_backup_at_v1';
  static const _driveAutoBackupKey = 'drive_auto_backup_v1';
  static const _driveAutoIntervalKey = 'drive_auto_interval_days_v1';
  static const _autoBackupPromptShownKey = 'auto_backup_prompt_shown_v1';
  // শেষ চেষ্টা ও তার ফলাফল (সফল/ব্যর্থের আসল কারণ) — Settings-এ
  // দেখানো হয়, যাতে ব্যাকআপ চুপচাপ ব্যর্থ হলে বোঝা যায়।
  static const _autoBackupAttemptAtKey = 'last_auto_backup_attempt_at_v1';
  static const _autoBackupAttemptResultKey =
      'last_auto_backup_attempt_result_v1';
  static const _driveBackupAttemptAtKey = 'last_drive_backup_attempt_at_v1';
  static const _driveBackupAttemptResultKey =
      'last_drive_backup_attempt_result_v1';

  /// পদ আইডি অনুযায়ী ফি পেমেন্টের রেকর্ড (User ID, Password, অবস্থা)।
  Future<Map<String, Map<String, dynamic>>> loadPayments() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_paymentsKey);
    if (raw == null) return {};
    try {
      final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      return map.map(
          (k, v) => MapEntry(k, Map<String, dynamic>.from(v as Map)));
    } catch (_) {
      return {};
    }
  }

  Future<void> savePayments(
      Map<String, Map<String, dynamic>> payments) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_paymentsKey, jsonEncode(payments));
  }

  /// হাতে যোগ করা আগের আবেদন (প্রতিষ্ঠান, পদ, User ID, Password, applyUrl)।
  Future<List<Map<String, dynamic>>> loadManualApplications() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_manualApplicationsKey);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveManualApplications(
      List<Map<String, dynamic>> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_manualApplicationsKey, jsonEncode(items));
  }

  Future<Set<String>> loadSavedCirculars() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_savedCircularsKey) ?? []).toSet();
  }

  Future<void> saveSavedCirculars(Set<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_savedCircularsKey, ids.toList());
  }

  Future<List<ApplicantProfile>> loadProfiles() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_profilesKey) ?? [];
    if (raw.isEmpty) {
      return [ApplicantProfile(id: 'p1', isDefault: true)];
    }
    final out = <ApplicantProfile>[];
    for (final s in raw) {
      try {
        out.add(ApplicantProfile.fromJson(
            Map<String, dynamic>.from(jsonDecode(s) as Map)));
      } catch (_) {}
    }
    if (out.isEmpty) return [ApplicantProfile(id: 'p1', isDefault: true)];
    if (!out.any((p) => p.isDefault)) out.first.isDefault = true;
    return out;
  }

  Future<void> saveProfiles(List<ApplicantProfile> profiles) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
        _profilesKey, profiles.map((p) => p.encode()).toList());
  }

  /// পদ (designation) আইডি অনুযায়ী আবেদন করা হয়েছে কিনা।
  Future<Set<String>> loadApplied() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_appliedKey) ?? []).toSet();
  }

  Future<void> saveApplied(Set<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_appliedKey, ids.toList());
  }

  Future<List<DocumentEntry>> loadDocuments() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_documentsKey) ?? [];
    final out = <DocumentEntry>[];
    for (final s in raw) {
      try {
        out.add(DocumentEntry.fromJson(
            Map<String, dynamic>.from(jsonDecode(s) as Map)));
      } catch (_) {}
    }
    return out;
  }

  Future<void> saveDocuments(List<DocumentEntry> docs) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
        _documentsKey, docs.map((d) => jsonEncode(d.toJson())).toList());
  }

  Future<bool> isSetupDone() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_setupDoneKey) ?? false;
  }

  Future<void> setSetupDone() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_setupDoneKey, true);
  }

  /// ব্যবহারকারী কোন সংস্করণের নীতিতে সম্মতি দিয়েছেন (০ = দেননি)।
  Future<int> acceptedPolicyVersion() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_policyAcceptedVersionKey) ?? 0;
  }

  Future<void> acceptPolicy(int version) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_policyAcceptedVersionKey, version);
  }

  /// সার্কুলার cache শেষ কখন save হয়েছে (অফলাইনে দেখানোর জন্য)।
  Future<DateTime?> circularsCacheAt() async {
    final prefs = await SharedPreferences.getInstance();
    final ms = prefs.getInt(_circularsCacheAtKey);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> saveCircularsCache(List<Circular> circulars) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _circularsCacheKey, jsonEncode(circulars.map((c) => c.toJson()).toList()));
    await prefs.setInt(
        _circularsCacheAtKey, DateTime.now().millisecondsSinceEpoch);
  }

  Future<List<Circular>> loadCircularsCache() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_circularsCacheKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final arr = jsonDecode(raw) as List;
      return arr
          .map((e) => Circular.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// যেসব পদের (designation) সার্কুলার আগেই দেখা হয়েছে — নতুন সার্কুলার
  /// শনাক্ত করতে ব্যবহৃত হয়, যাতে একই সার্কুলারে বারবার নোটিফিকেশন না আসে।
  Future<Set<String>> loadSeenDesignationIds() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_seenDesignationsKey) ?? []).toSet();
  }

  Future<void> saveSeenDesignationIds(Set<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_seenDesignationsKey, ids.toList());
  }

  /// প্রথমবারের baseline সেভ হয়েছে কিনা। প্রথম চেকে সব বর্তমান সার্কুলার
  /// "দেখা" ধরে নেওয়া হয় — নইলে পুরনো সব সার্কুলারে একসাথে নোটিফিকেশন আসত।
  Future<bool> isSeenInitialized() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_seenInitializedKey) ?? false;
  }

  Future<void> setSeenInitialized() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_seenInitializedKey, true);
  }

  /// নতুন সার্কুলারের নোটিফিকেশন চালু আছে কিনা (ডিফল্ট: চালু)।
  Future<bool> circularNotificationsEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_circularNotificationsKey) ?? true;
  }

  Future<void> setCircularNotificationsEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_circularNotificationsKey, value);
  }

  /// হালকা background চেকের জন্য: শেষবার দেখা মোট পদের সংখ্যা।
  Future<int?> loadLastCircularTotal() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_lastCircularTotalKey);
  }

  Future<void> saveLastCircularTotal(int total) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lastCircularTotalKey, total);
  }

  /// শেষ পূর্ণ (সব পেজ) চেকের সময় — দিনে অন্তত একবার পূর্ণ চেক হয়।
  Future<DateTime?> loadLastFullCheckAt() async {
    final prefs = await SharedPreferences.getInstance();
    final ms = prefs.getInt(_lastFullCheckAtKey);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> saveLastFullCheckAt(DateTime at) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lastFullCheckAtKey, at.millisecondsSinceEpoch);
  }

  /// শেষ background (WorkManager) চেকের সময় — Settings-এ দেখানো হয়,
  /// যাতে background সত্যিই চলছে কিনা চোখে দেখা যায়।
  Future<DateTime?> loadLastBackgroundCheckAt() async {
    final prefs = await SharedPreferences.getInstance();
    final ms = prefs.getInt(_lastBackgroundCheckAtKey);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> saveLastBackgroundCheckAt(DateTime at) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lastBackgroundCheckAtKey, at.millisecondsSinceEpoch);
  }

  /// Battery "No restrictions" চালুর অনুরোধ শেষবার কখন দেখানো হয়েছে।
  Future<DateTime?> loadBatteryPromptAt() async {
    final prefs = await SharedPreferences.getInstance();
    final ms = prefs.getInt(_batteryPromptAtKey);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> saveBatteryPromptAt(DateTime at) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_batteryPromptAtKey, at.millisecondsSinceEpoch);
  }

  /// অটো ব্যাকআপের ব্যবধান: off / daily / weekly / monthly।
  /// ডিফল্ট বন্ধ — ব্যবহারকারী নিজে বেছে চালু করবেন।
  Future<String> autoBackupFrequency() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_autoBackupFrequencyKey) ?? 'off';
  }

  Future<void> setAutoBackupFrequency(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_autoBackupFrequencyKey, value);
  }

  Future<DateTime?> lastAutoBackupAt() async {
    final prefs = await SharedPreferences.getInstance();
    final ms = prefs.getInt(_lastAutoBackupAtKey);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> saveLastAutoBackupAt(DateTime at) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lastAutoBackupAtKey, at.millisecondsSinceEpoch);
  }

  /// লোকাল অটো ব্যাকআপের শেষ চেষ্টা: কখন ও ফলাফল কী
  /// (সফল, নাকি ব্যর্থ হলে আসল কারণসহ)।
  Future<void> saveAutoBackupAttempt(DateTime at, String result) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_autoBackupAttemptAtKey, at.millisecondsSinceEpoch);
    await prefs.setString(_autoBackupAttemptResultKey, result);
  }

  Future<({DateTime? at, String? result})> autoBackupAttempt() async {
    final prefs = await SharedPreferences.getInstance();
    final ms = prefs.getInt(_autoBackupAttemptAtKey);
    return (
      at: ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms),
      result: prefs.getString(_autoBackupAttemptResultKey),
    );
  }

  /// Google Drive ব্যাকআপে বাছা অ্যাকাউন্টের email (দেখানোর জন্য)।
  Future<String?> driveAccountEmail() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_driveAccountEmailKey);
  }

  Future<void> saveDriveAccountEmail(String? email) async {
    final prefs = await SharedPreferences.getInstance();
    if (email == null) {
      await prefs.remove(_driveAccountEmailKey);
    } else {
      await prefs.setString(_driveAccountEmailKey, email);
    }
  }

  Future<DateTime?> lastDriveBackupAt() async {
    final prefs = await SharedPreferences.getInstance();
    final ms = prefs.getInt(_lastDriveBackupAtKey);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> saveLastDriveBackupAt(DateTime at) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lastDriveBackupAtKey, at.millisecondsSinceEpoch);
  }

  /// Drive ব্যাকআপের শেষ চেষ্টা: কখন ও ফলাফল কী
  /// (সফল, নাকি ব্যর্থ হলে আসল কারণসহ)।
  Future<void> saveDriveBackupAttempt(DateTime at, String result) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_driveBackupAttemptAtKey, at.millisecondsSinceEpoch);
    await prefs.setString(_driveBackupAttemptResultKey, result);
  }

  Future<({DateTime? at, String? result})> driveBackupAttempt() async {
    final prefs = await SharedPreferences.getInstance();
    final ms = prefs.getInt(_driveBackupAttemptAtKey);
    return (
      at: ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms),
      result: prefs.getString(_driveBackupAttemptResultKey),
    );
  }

  /// Drive অটো ব্যাকআপ (প্রতিদিন, অ্যাপ খুললে) চালু কিনা।
  Future<bool> driveAutoBackupEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_driveAutoBackupKey) ?? false;
  }

  Future<void> setDriveAutoBackupEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_driveAutoBackupKey, value);
  }

  /// Drive অটো ব্যাকাপের ব্যবধান (দিন): ১ প্রতিদিন, ৭ সাপ্তাহিক,
  /// ৩০ মাসিক। পুরনো ব্যবহারকারীর জন্য ডিফল্ট ১ (প্রতিদিন)।
  Future<int> driveAutoBackupIntervalDays() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_driveAutoIntervalKey) ?? 1;
  }

  Future<void> setDriveAutoBackupIntervalDays(int days) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_driveAutoIntervalKey, days);
  }

  /// অটো ব্যাকাপের পর্দা একবার দেখানো হয়েছে কিনা।
  Future<bool> autoBackupPromptShown() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_autoBackupPromptShownKey) ?? false;
  }

  Future<void> setAutoBackupPromptShown() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoBackupPromptShownKey, true);
  }
}
