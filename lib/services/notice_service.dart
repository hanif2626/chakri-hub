import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'notification_service.dart';

/// রেজাল্ট/অ্যাডমিট/পরীক্ষার নোটিশ — আবেদন থাকুক বা না থাকুক,
/// সবার জন্য দেখানো হয়।
class NoticeItem {
  final String id;
  final String title;
  final String org;
  final DateTime date;
  final String category; // result | admit | exam
  final String? pdfUrl;
  final String pageUrl;
  final String source;

  const NoticeItem({
    required this.id,
    required this.title,
    required this.org,
    required this.date,
    required this.category,
    required this.pdfUrl,
    required this.pageUrl,
    required this.source,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'org': org,
        'date': date.toIso8601String(),
        'category': category,
        'pdfUrl': pdfUrl,
        'pageUrl': pageUrl,
        'source': source,
      };

  factory NoticeItem.fromJson(Map<String, dynamic> j) => NoticeItem(
        id: j['id']?.toString() ?? '',
        title: j['title']?.toString() ?? '',
        org: j['org']?.toString() ?? '',
        date: DateTime.tryParse(j['date']?.toString() ?? '') ??
            DateTime.now(),
        category: j['category']?.toString() ?? 'result',
        pdfUrl: j['pdfUrl']?.toString(),
        pageUrl: j['pageUrl']?.toString() ?? '',
        source: j['source']?.toString() ?? '',
      );
}

/// দুই সোর্স থেকে নোটিশ আনে:
/// ১) board.akibh.dev-এর JSON (Teletalk AllJobs + Bangladesh Bank,
///    category ও তারিখসহ; PDF লিংক অফিসিয়াল সাইটের)।
/// ২) jobstestbd.com-এর RSS (সব প্রতিষ্ঠানের রেজাল্ট/অ্যাডমিট পোস্ট,
///    ভেতরে অফিসিয়াল PDF লিংক থাকে)।
/// একটা সোর্স বন্ধ থাকলেও অন্যটা দিয়ে তালিকা আসবে।
class NoticeService {
  static const _cacheKey = 'notices_cache_v1';
  static const _seenKey = 'notices_seen_v1';
  static const _seenInitKey = 'notices_seen_init_v1';

  static const _ua =
      'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/120 Mobile Safari/537.36';

  /// ফিড থেকে আসা ইংরেজি শিরোনাম/প্রতিষ্ঠান/সূত্র বাংলায় দেখানো হয়।
  static String bnText(String input) {
    var out = input;
    const phrases = <String, String>{
      'written exam result': 'লিখিত পরীক্ষার রেজাল্ট',
      'mcq exam result': 'এমসিকিউ পরীক্ষার রেজাল্ট',
      'practical test result': 'ব্যবহারিক পরীক্ষার রেজাল্ট',
      'viva voce result': 'মৌখিক পরীক্ষার রেজাল্ট',
      'viva result': 'মৌখিক পরীক্ষার রেজাল্ট',
      'exam result': 'পরীক্ষার রেজাল্ট',
      'admit card': 'অ্যাডমিট কার্ড',
      'exam date': 'পরীক্ষার তারিখ',
      'seat plan': 'আসন বিন্যাস',
      'practical test': 'ব্যবহারিক পরীক্ষা',
      'written test': 'লিখিত পরীক্ষা',
      'written exam': 'লিখিত পরীক্ষা',
      'bangladesh bank': 'বাংলাদেশ ব্যাংক',
      'jobs test bd': 'জবস টেস্ট বিডি',
      'jobstestbd': 'জবস টেস্ট বিডি',
      'teletalk': 'টেলিটক',
      'result': 'রেজাল্ট',
      'admit': 'অ্যাডমিট',
      'exam': 'পরীক্ষা',
      'viva': 'মৌখিক পরীক্ষা',
      'notice': 'নোটিশ',
      'published': 'প্রকাশিত',
      'download': 'ডাউনলোড',
      'routine': 'রুটিন',
      'mcq': 'এমসিকিউ',
      'pdf': 'পিডিএফ',
    };
    for (final e in phrases.entries) {
      out = out.replaceAll(
          RegExp(r'\b' + RegExp.escape(e.key) + r'\b', caseSensitive: false),
          e.value);
    }
    const bnDigits = '০১২৩৪৫৬৭৮৯';
    out = out.replaceAllMapped(
        RegExp(r'[0-9]'), (m) => bnDigits[int.parse(m.group(0)!)]);
    return out;
  }

  NoticeItem _bangla(NoticeItem e) => NoticeItem(
        id: e.id,
        title: bnText(e.title),
        org: bnText(e.org),
        date: e.date,
        category: e.category,
        pdfUrl: e.pdfUrl,
        pageUrl: e.pageUrl,
        source: bnText(e.source),
      );

  /// আজ ও গত দুই দিনের নোটিশ (তারিখ অনুযায়ী নতুন আগে)।
  Future<List<NoticeItem>> fetchRecent() async {
    final items = <NoticeItem>[];
    try {
      items.addAll(await _fetchBoard());
    } catch (_) {}
    try {
      items.addAll(await _fetchRss());
    } catch (_) {}
    final cutoff = DateTime.now().subtract(const Duration(days: 3));
    final seenTitles = <String>{};
    final out = <NoticeItem>[];
    items.sort((a, b) => b.date.compareTo(a.date));
    for (final item in items) {
      if (item.date.isBefore(cutoff)) continue;
      if (item.category == 'job') continue;
      final key = item.title.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
      if (!seenTitles.add(key)) continue;
      out.add(_bangla(item));
    }
    if (out.isNotEmpty) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          _cacheKey, jsonEncode(out.map((e) => e.toJson()).toList()));
      return out;
    }
    return _loadCache();
  }

  Future<List<NoticeItem>> _loadCache() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_cacheKey);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) =>
              _bangla(NoticeItem.fromJson(Map<String, dynamic>.from(e as Map))))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<NoticeItem>> _fetchBoard() async {
    final res = await http
        .get(Uri.parse('https://board.akibh.dev/notices.json'),
            headers: {'user-agent': _ua})
        .timeout(const Duration(seconds: 25));
    if (res.statusCode != 200) return [];
    final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map;
    final notices = (data['notices'] as List?) ?? const [];
    final out = <NoticeItem>[];
    for (final raw in notices) {
      final n = Map<String, dynamic>.from(raw as Map);
      final category = n['category']?.toString() ?? '';
      if (category != 'result' && category != 'admit' && category != 'exam') {
        continue;
      }
      final url = n['url']?.toString() ?? '';
      final date = DateTime.tryParse(n['publishedAt']?.toString() ?? '');
      if (date == null) continue;
      out.add(NoticeItem(
        id: n['id']?.toString() ?? url,
        title: n['title']?.toString() ?? '',
        org: n['organization']?.toString() ??
            (n['sourceId'] == 'bb-erecruitment' ? 'Bangladesh Bank' : ''),
        date: date,
        category: category,
        pdfUrl: url.toLowerCase().contains('.pdf') ? url : null,
        pageUrl: url,
        source: n['sourceId'] == 'bb-erecruitment'
            ? 'Bangladesh Bank'
            : 'Teletalk',
      ));
    }
    return out;
  }

  Future<List<NoticeItem>> _fetchRss() async {
    final res = await http
        .get(Uri.parse('https://jobstestbd.com/feed/'),
            headers: {'user-agent': _ua})
        .timeout(const Duration(seconds: 25));
    if (res.statusCode != 200) return [];
    final xml = utf8.decode(res.bodyBytes, allowMalformed: true);
    final out = <NoticeItem>[];
    for (final match
        in RegExp(r'<item>(.*?)</item>', dotAll: true).allMatches(xml)) {
      final item = match.group(1)!;
      final title = _xmlText(item, 'title');
      final link = _xmlText(item, 'link');
      final pubDate = _xmlText(item, 'pubDate');
      final date = _parseRfc822(pubDate);
      if (title.isEmpty || date == null) continue;
      final category = _categorize(title);
      if (category == null) continue;
      final content = _xmlText(item, 'content:encoded');
      out.add(NoticeItem(
        id: 'rss:$link',
        title: title,
        org: _extractOrg(content),
        date: date,
        category: category,
        pdfUrl: _extractPdf(content),
        pageUrl: link,
        source: 'Jobs Test BD',
      ));
    }
    return out;
  }

  String? _categorize(String title) {
    final t = title.toLowerCase();
    if (t.contains('result')) return 'result';
    if (t.contains('admit')) return 'admit';
    if (t.contains('exam date') ||
        t.contains('seat plan') ||
        t.contains('viva') ||
        t.contains('routine') ||
        t.contains('practical test')) {
      return 'exam';
    }
    return null;
  }

  String _xmlText(String xml, String tag) {
    final m = RegExp('<$tag>(.*?)</$tag>', dotAll: true).firstMatch(xml);
    if (m == null) return '';
    var v = m.group(1)!.trim();
    v = v.replaceAll(RegExp(r'^<!\[CDATA\['), '');
    v = v.replaceAll(RegExp(r'\]\]>$'), '');
    return _unescape(v.trim());
  }

  String _unescape(String s) => s
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#039;', "'")
      .replaceAll('&apos;', "'");

  String _extractOrg(String html) {
    final m = RegExp(r'Organization Name:\s*([^<]+)').firstMatch(html);
    return m == null ? '' : _unescape(m.group(1)!.trim());
  }

  String? _extractPdf(String html) {
    final links = RegExp(r'href="([^"]+\.pdf[^"]*)"', caseSensitive: false)
        .allMatches(html)
        .map((m) => _unescape(m.group(1)!))
        .toList();
    if (links.isEmpty) return null;
    // অফিসিয়াল সাইটের PDF আগে (aggregator-এর নিজের ডোমেইন বাদে)।
    for (final link in links) {
      if (!link.contains('jobstestbd.com')) return link;
    }
    return links.first;
  }

  DateTime? _parseRfc822(String s) {
    // উদাহরণ: Tue, 08 Dec 2026 08:41:14 +0000
    final m = RegExp(
            r'(\d{1,2})\s+(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)\s+(\d{4})\s+(\d{2}):(\d{2}):(\d{2})')
        .firstMatch(s);
    if (m == null) return DateTime.tryParse(s);
    const months = {
      'Jan': 1, 'Feb': 2, 'Mar': 3, 'Apr': 4, 'May': 5, 'Jun': 6,
      'Jul': 7, 'Aug': 8, 'Sep': 9, 'Oct': 10, 'Nov': 11, 'Dec': 12,
    };
    return DateTime.utc(
      int.parse(m.group(3)!),
      months[m.group(2)!]!,
      int.parse(m.group(1)!),
      int.parse(m.group(4)!),
      int.parse(m.group(5)!),
      int.parse(m.group(6)!),
    ).toLocal();
  }

  /// নতুন রেজাল্ট এলে নোটিফিকেশন। প্রথমবার baseline ধরে নেওয়া হয়,
  /// যাতে পুরনো রেজাল্টে একসাথে নোটিফিকেশন না আসে।
  Future<void> checkNewResults() async {
    final items = await fetchRecent();
    final results = items.where((e) => e.category == 'result').toList();
    if (results.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final seen = (prefs.getStringList(_seenKey) ?? []).toSet();
    final initialized = prefs.getBool(_seenInitKey) ?? false;
    final fresh = results.where((e) => !seen.contains(e.id)).toList();
    seen.addAll(results.map((e) => e.id));
    await prefs.setStringList(_seenKey, seen.toList());
    if (!initialized) {
      await prefs.setBool(_seenInitKey, true);
      return;
    }
    if (fresh.isEmpty) return;
    await NotificationService.initialize();
    if (fresh.length == 1) {
      await NotificationService.show(
        title: 'নতুন রেজাল্ট বেরিয়েছে',
        body: fresh.first.title,
        payload: 'tracker:result',
      );
    } else {
      await NotificationService.show(
        title: 'নতুন রেজাল্ট বেরিয়েছে',
        body: '${fresh.length}টি নতুন রেজাল্ট এসেছে — ট্র্যাকারের রেজাল্ট ট্যাবে দেখুন',
        payload: 'tracker:result',
      );
    }
  }
}
