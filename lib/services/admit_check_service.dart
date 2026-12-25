import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'notification_service.dart';
import 'profile_store.dart';

/// আবেদন করা পদের টেলিটক সাইটের Notice Board বদলালে
/// (অ্যাডমিট/পরীক্ষা/রেজাল্ট নোটিশ) ব্যবহারকারীকে জানায়।
class AdmitCheckService {
  static const _hashKey = 'notice_hashes_v1';

  Future<void> checkNow() async {
    final store = ProfileStore();
    final payments = await store.loadPayments();
    // হাতে যোগ করা আগের আবেদনও অ্যাডমিট যাচাইয়ে থাকবে।
    for (final item in await store.loadManualApplications()) {
      final id = item['id']?.toString() ?? '';
      if (id.isEmpty) continue;
      payments[id] = {
        'paid': true,
        'org': item['org'],
        'post': item['post'],
        'applyUrl': item['applyUrl'],
        'userId': item['userId'],
        'password': item['password'],
      };
    }
    if (payments.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final hashes = <String, String>{};
    final raw = prefs.getString(_hashKey);
    if (raw != null) {
      (jsonDecode(raw) as Map).forEach((k, v) => hashes['$k'] = '$v');
    }
    var changed = false;
    for (final entry in payments.entries) {
      final record = entry.value;
      if (record['paid'] != true) continue;
      final applyUrl = record['applyUrl']?.toString() ?? '';
      final uri = Uri.tryParse(applyUrl);
      if (uri == null || uri.host.isEmpty) continue;
      // সরাসরি অ্যাডমিট পেজ যাচাই: প্রকাশ না হলে পেজে লাল বার্তা থাকে।
      try {
        final admitRes = await http
            .get(Uri.parse('https://${uri.host}/admitcard/'))
            .timeout(const Duration(seconds: 20));
        final admitBody = admitRes.body.toLowerCase();
        final published = admitRes.statusCode == 200 &&
            !admitBody.contains('has not been published') &&
            (admitBody.contains('user id') || admitBody.contains('password'));
        final admitKey = 'admit_${entry.key}';
        if (published && hashes[admitKey] != 'yes') {
          hashes[admitKey] = 'yes';
          changed = true;
          await NotificationService.show(
            title: 'অ্যাডমিট কার্ড পাওয়া যাচ্ছে',
            body:
                '${record['org'] ?? ''} ${record['post'] ?? ''} — User ID ও Password দিয়ে অ্যাডমিট নামান',
            payload: 'tracker:admit',
          );
        }
      } catch (_) {}
      try {
        final res = await http
            .get(Uri.parse('https://${uri.host}/'))
            .timeout(const Duration(seconds: 20));
        if (res.statusCode != 200) continue;
        final body = res.body.toLowerCase();
        final notice = _extractNotice(body);
        if (notice.isEmpty) continue;
        final hash = notice.hashCode.toString();
        final previous = hashes[entry.key];
        if (previous != null && previous != hash) {
          await NotificationService.show(
            title: 'নতুন নোটিশ এসেছে',
            body:
                '${record['org'] ?? ''} ${record['post'] ?? ''} — অ্যাডমিট/পরীক্ষার নোটিশ দেখুন',
            payload: 'tracker:notice',
          );
        }
        if (previous != hash) {
          hashes[entry.key] = hash;
          changed = true;
        }
      } catch (_) {}
    }
    if (changed) await prefs.setString(_hashKey, jsonEncode(hashes));
  }

  /// ওই প্রতিষ্ঠানের অ্যাডমিট প্রকাশ হয়েছে কিনা সরাসরি যাচাই।
  static Future<bool> isAdmitPublished(String applyUrl) async {
    final uri = Uri.tryParse(applyUrl);
    if (uri == null || uri.host.isEmpty) return false;
    try {
      final res = await http
          .get(Uri.parse('https://${uri.host}/admitcard/'))
          .timeout(const Duration(seconds: 20));
      final body = res.body.toLowerCase();
      return res.statusCode == 200 &&
          !body.contains('has not been published') &&
          (body.contains('user id') || body.contains('password'));
    } catch (_) {
      return false;
    }
  }

  String _extractNotice(String body) {
    final keywords = ['admit', 'exam', 'result', 'notice', 'অ্যাডমিট', 'পরীক্ষা'];
    final buffer = StringBuffer();
    for (final line in body.split('\n')) {
      final clean = line.replaceAll(RegExp(r'<[^>]*>'), ' ').trim();
      if (clean.length < 10 || clean.length > 300) continue;
      if (keywords.any(clean.contains)) buffer.writeln(clean);
    }
    return buffer.toString();
  }
}
