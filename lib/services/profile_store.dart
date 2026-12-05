import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';

class ProfileStore {
  static const _key = 'profiles_v1';
  static const _appliedKey = 'applied_v1';

  Future<List<ApplicantProfile>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_key) ?? [];
    if (raw.isEmpty) {
      return [ApplicantProfile(id: 'p1', isDefault: true)];
    }
    return raw
        .map((s) => ApplicantProfile.fromJson(jsonDecode(s) as Map<String, dynamic>))
        .toList();
  }

  Future<void> save(List<ApplicantProfile> profiles) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, profiles.map((p) => p.encode()).toList());
  }

  Future<Set<String>> loadApplied() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_appliedKey) ?? []).toSet();
  }

  Future<void> saveApplied(Set<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_appliedKey, ids.toList());
  }
}
