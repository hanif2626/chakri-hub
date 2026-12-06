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
}
