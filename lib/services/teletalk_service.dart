import 'dart:convert';
import 'package:http/http.dart' as http;
import '../data/sample_data.dart';
import '../models/models.dart';
import 'profile_store.dart';

/// Teletalk AllJobs (alljobs.teletalk.com.bd) থেকে চলমান সরকারি চাকরির
/// সার্কুলার আনে — My Manager-এর teletalk_source থেকে নেওয়া পদ্ধতি।
/// নেটওয়ার্ক ব্যর্থ হলে ক্যাশ, ক্যাশ না থাকলে নমুনা ডেটা দেখায়।
class TeletalkService {
  static const _site = 'https://alljobs.teletalk.com.bd';
  static const _api = '$_site/api/v1/published-jobs/search';
  static const _ua =
      'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Mobile Safari/537.36';

  final ProfileStore _store;
  TeletalkService(this._store);

  Future<String> _get(String url) async {
    Object? last;
    for (var i = 0; i < 2; i++) {
      try {
        final res = await http.get(Uri.parse(url), headers: {
          'user-agent': _ua,
          'accept': 'application/json',
          'accept-language': 'bn,en;q=0.8',
        }).timeout(const Duration(seconds: 20));
        if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
        return utf8.decode(res.bodyBytes);
      } catch (e) {
        last = e;
        await Future<void>.delayed(Duration(seconds: i + 1));
      }
    }
    throw Exception('$last');
  }

  static DateTime? _bdDate(Object? iso) {
    final d = DateTime.tryParse((iso ?? '').toString());
    if (d == null) return null;
    final t = d.toUtc().add(const Duration(hours: 6));
    return DateTime(t.year, t.month, t.day);
  }

  /// শুধু লাইভ সার্ভার থেকে সার্কুলার আনে; ব্যর্থ হলে null।
  /// background নোটিফিকেশন চেকে এটাই ব্যবহৃত হয় — ক্যাশ বা নমুনা
  /// ডেটা থেকে কখনো নোটিফিকেশন আসবে না।
  Future<List<Circular>?> fetchLiveCirculars() async {
    try {
      final circulars = await _fetchAll();
      return circulars.isEmpty ? null : circulars;
    } catch (_) {
      return null;
    }
  }

  /// সার্কুলার আনে। ফেরত: (তালিকা, নোট) — নোট থাকলে UI-তে ছোট করে দেখায়।
  Future<({List<Circular> circulars, String? note})> loadCirculars() async {
    try {
      final circulars = await _fetchAll();
      if (circulars.isNotEmpty) {
        await _store.saveCircularsCache(circulars);
        return (circulars: circulars, note: null);
      }
      throw Exception('empty');
    } catch (_) {
      final cached = await _store.loadCircularsCache();
      if (cached.isNotEmpty) {
        return (
          circulars: cached,
          note: 'ইন্টারনেট পাওয়া যাচ্ছে না — সেভ করা সার্কুলার দেখানো হচ্ছে',
        );
      }
      return (
        circulars: sampleCirculars,
        note: 'ইন্টারনেট পাওয়া যাচ্ছে না — নমুনা সার্কুলার দেখানো হচ্ছে',
      );
    }
  }

  // সার্ভার limit=100 চাইলেও পেজে ২০টি করে দেয়, তাই API-র count
  // পর্যন্ত loop চালাতে হয়; 40 পেজ নিরাপত্তা cap (৮০০ পদ পর্যন্ত)।
  Future<List<Circular>> _fetchAll({int maxPages = 40}) async {
    final byOrg = <String, List<Map<String, dynamic>>>{};
    var total = 0;
    var seen = 0;
    for (var page = 1; page <= maxPages; page++) {
      final body = await _get('$_api?page=$page&limit=100&org=1');
      final m = Map<String, dynamic>.from(jsonDecode(body) as Map);
      total = (m['count'] as num?)?.toInt() ?? total;
      final list = (m['govtJobs'] as List?) ?? const [];
      if (list.isEmpty) break;
      for (final e in list) {
        final job = Map<String, dynamic>.from(e as Map);
        final orgKey =
            '${job['organization_id'] ?? ''}|${job['org_name'] ?? ''}';
        byOrg.putIfAbsent(orgKey, () => []).add(job);
        seen++;
      }
      if (total > 0 && seen >= total) break;
    }

    final circulars = <Circular>[];
    byOrg.forEach((orgKey, jobs) {
      final first = jobs.first;
      DateTime? deadline;
      final designations = <Designation>[];
      final today = DateTime.now();
      final todayStart = DateTime(today.year, today.month, today.day);
      for (final job in jobs) {
        final dl = _bdDate(job['deadline_date']);
        // মেয়াদ শেষ হয়ে গেলে সেই পদ আর দেখানো হবে না।
        if (dl != null && dl.isBefore(todayStart)) continue;
        if (dl != null && (deadline == null || dl.isBefore(deadline))) {
          deadline = dl;
        }
        final pid = (job['job_primary_id'] as num?)?.toInt() ?? 0;
        final oid = (job['organization_id'] as num?)?.toInt();
        designations.add(Designation(
          id: (job['job_id'] ?? 'job$pid').toString(),
          titleBn: (job['job_title_bn'] ?? '').toString().trim(),
          titleEn: (job['job_title'] ?? '').toString().trim(),
          vacancy: int.tryParse((job['vacancy'] ?? '').toString()),
          applyUrl: (job['application_site_url'] ?? '').toString().trim(),
          detailsUrl: (oid == null || pid == 0)
              ? '$_site/jobs?orgid=1'
              : '$_site/jobs/government/$oid?jobId=$pid',
          primaryId: pid,
        ));
      }
      if (designations.isEmpty) return;
      circulars.add(Circular(
        id: 'org-$orgKey',
        orgName: (first['org_name'] ?? '').toString().trim(),
        orgNameBn: (first['org_name_bn'] ?? '').toString().trim(),
        deadline: deadline,
        designations: designations,
      ));
    });
    circulars.sort((a, b) {
      final ad = a.deadline, bd = b.deadline;
      if (ad == null && bd == null) return 0;
      if (ad == null) return 1;
      if (bd == null) return -1;
      return ad.compareTo(bd);
    });
    return circulars;
  }

  /// সার্কুলারের বিজ্ঞপ্তি PDF-এর লিংক খোঁজে (বিস্তারিত API থেকে)।
  Future<String?> fetchAdvertisementUrl(int primaryId) async {
    if (primaryId == 0) return null;
    try {
      final body =
          await _get('$_site/api/v1/govt-jobs/public-details?id=$primaryId');
      final m = Map<String, dynamic>.from(jsonDecode(body) as Map);
      final details = Map<String, dynamic>.from((m['details'] as Map?) ?? {});
      final path = (details['advertisement_file'] ?? '').toString().trim();
      if (path.isEmpty) return null;
      if (path.startsWith('http://') || path.startsWith('https://')) return path;
      final p = path.replaceFirst(RegExp(r'^/+'), '');
      final noPublic = p.replaceFirst(RegExp(r'^public/'), '');
      final candidates = <String>[
        '$_site/media/$p',
        '$_site/media/$noPublic',
        '$_site/$noPublic',
        '$_site/$p',
        '$_site/storage/$noPublic',
        '$_site/files/$noPublic',
        '$_site/api/v1/$noPublic',
      ];
      for (final u in candidates) {
        try {
          final r = await http.get(Uri.parse(u), headers: {
            'user-agent': _ua,
            'range': 'bytes=0-1023',
          }).timeout(const Duration(seconds: 8));
          final ct = (r.headers['content-type'] ?? '').toLowerCase();
          final magic = r.bodyBytes.length >= 4 &&
              String.fromCharCodes(r.bodyBytes.take(4)) == '%PDF';
          if ((r.statusCode == 200 || r.statusCode == 206) &&
              (magic || ct.contains('pdf') || ct.contains('octet-stream'))) {
            return u;
          }
        } catch (_) {}
      }
      return '$_site/media/$p';
    } catch (_) {
      return null;
    }
  }

  /// পদটি প্রোফাইলের লক্ষ্য/জেলার সাথে মেলে কিনা।
  /// স্থায়ী জেলা শুধু মিলের কাজে ব্যবহৃত হয় — Home-এ দেখানো হয় না।
  static bool designationMatches(
      Designation d, Circular c, ApplicantProfile profile) {
    final hay =
        '${d.titleBn} ${d.titleEn} ${c.orgNameBn} ${c.orgName}'.toLowerCase();
    for (final target in profile.targets) {
      final keywords = ApplicantProfile.targetKeywords[target] ??
          [target.toLowerCase()];
      for (final k in keywords) {
        if (hay.contains(k.toLowerCase())) return true;
      }
    }
    final district = profile.get('permanentDistrict');
    if (district.isNotEmpty &&
        hay.contains(district.toLowerCase()) &&
        profile.targets.isNotEmpty) {
      return true;
    }
    return false;
  }

  static List<Circular> personalized(
      List<Circular> all, ApplicantProfile profile) {
    if (profile.targets.isEmpty) return const [];
    final out = <Circular>[];
    for (final c in all) {
      final matched = c.designations
          .where((d) => designationMatches(d, c, profile))
          .toList();
      if (matched.isNotEmpty) {
        out.add(Circular(
          id: c.id,
          orgName: c.orgName,
          orgNameBn: c.orgNameBn,
          deadline: c.deadline,
          designations: matched,
          isSample: c.isSample,
        ));
      }
    }
    return out;
  }
}
