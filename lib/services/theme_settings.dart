import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// অ্যাপের নিজস্ব থিম সেটিং — ফোনের মোডের উপর নির্ভর করে না।
/// ব্যবহারকারী সেটিংস থেকে নরমাল বা ডার্ক বেছে নেন; পছন্দ সেভ থাকে।
class ThemeSettings {
  static const _key = 'app_theme_dark_v1';
  static final ValueNotifier<bool> dark = ValueNotifier<bool>(false);

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    dark.value = prefs.getBool(_key) ?? false;
  }

  static Future<void> setDark(bool value) async {
    dark.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, value);
  }
}
