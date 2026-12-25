import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/models.dart';
import 'profile_store.dart';

/// Teletalk AllJobs (alljobs.teletalk.com.bd) থেকে চলমান সরকারি চাকরির
/// সার্কুলার আনে — My Manager-এর teletalk_source থেকে নেওয়া পদ্ধতি।
/// নেটওয়ার্ক ব্যর্থ হলে cache করা আসল সার্কুলার দেখায়;
/// cache-ও না থাকলে খালি তালিকা (UI "No internet" দেখাবে)।
/// নমুনা/বানানো সার্কুলার কখনো দেখানো হয় না।
class TeletalkService {
  static const _site = 'https://alljobs.teletalk.com.bd';
  static const _api = '$_site/api/v1/published-jobs/search';
  static const _ua =
      'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Mobile Safari/537.36';

  final ProfileStore _store;
  TeletalkService(this._store);

  Future<String> _get(String url,
      {Duration timeout = const Duration(seconds: 20), int retries = 2}) async {
    Object? last;
    for (var i = 0; i < retries; i++) {
      try {
        final res = await http.get(Uri.parse(url), headers: {
          'user-agent': _ua,
          'accept': 'application/json',
          'accept-language': 'bn,en;q=0.8',
        }).timeout(timeout);
        if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
        return utf8.decode(res.bodyBytes);
      } catch (e) {
        last = e;
        if (i + 1 < retries) {
          await Future<void>.delayed(Duration(seconds: i + 1));
        }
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
  /// background নোটিফিকেশন চেকে এটাই ব্যবহৃত হয় — cache ডেটা
  /// থেকে কখনো নোটিফিকেশন আসবে না।
  Future<List<Circular>?> fetchLiveCirculars() async {
    try {
      final circulars = await _fetchAll();
      return circulars.isEmpty ? null : circulars;
    } catch (_) {
      return null;
    }
  }

  /// হালকা চেক: শুধু প্রথম পেজ এনে মোট পদের সংখ্যা ও প্রথম পেজের
  /// পদগুলোর আইডি দেয়। ধীর নেটে সব পেজ নামানোর বদলে background
  /// চেকে আগে এটা দিয়ে দেখা হয় কিছু বদলেছে কিনা। ব্যর্থ হলে null।
  Future<({int total, Set<String> firstPageIds})?> fetchCircularProbe() async {
    try {
      final body = await _get('$_api?page=1&limit=100&org=1');
      final m = Map<String, dynamic>.from(jsonDecode(body) as Map);
      final total = (m['count'] as num?)?.toInt() ?? 0;
      final list = (m['govtJobs'] as List?) ?? const [];
      final ids = <String>{
        for (final e in list)
          ((e as Map)['job_id'] ?? '').toString(),
      }..remove('');
      if (total == 0 && ids.isEmpty) return null;
      return (total: total, firstPageIds: ids);
    } catch (_) {
      return null;
    }
  }

  /// সার্কুলার আনে। offline=true হলে তালিকাটা cache থেকে এসেছে
  /// (cacheAt = শেষ update-এর সময়); cache-ও না থাকলে তালিকা খালি।
  Future<
      ({
        List<Circular> circulars,
        String? note,
        bool offline,
        DateTime? cacheAt
      })> loadCirculars() async {
    try {
      final circulars = await _fetchAll();
      if (circulars.isNotEmpty) {
        await _store.saveCircularsCache(circulars);
        return (
          circulars: circulars,
          note: null,
          offline: false,
          cacheAt: DateTime.now(),
        );
      }
      throw Exception('empty');
    } catch (_) {
      // মেয়াদ পেরিয়ে যাওয়া cache সার্কুলার অফলাইনেও দেখানো হবে না —
      // save করা শেষ তারিখ দিয়েই হিসাব হয়, ইন্টারনেট লাগে না।
      final cached = (await _store.loadCircularsCache())
          .where((c) => !c.isExpired)
          .toList();
      final cacheAt = await _store.circularsCacheAt();
      if (cached.isNotEmpty) {
        return (
          circulars: cached,
          note: 'ইন্টারনেট নেই — শেষ update: ${_fmtDateTime(cacheAt)}',
          offline: true,
          cacheAt: cacheAt,
        );
      }
      return (
        circulars: const <Circular>[],
        note: null,
        offline: true,
        cacheAt: cacheAt,
      );
    }
  }

  static String _fmtDateTime(DateTime? d) {
    if (d == null) return 'জানা নেই';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} '
        '${two(d.hour)}:${two(d.minute)}';
  }

  // সার্ভার limit=100 চাইলেও পেজে ২০টি করে দেয়, তাই API-র count
  // পর্যন্ত loop চালাতে হয়; 40 পেজ নিরাপত্তা cap (৮০০ পদ পর্যন্ত)।
  Future<List<Circular>> _fetchAll({int maxPages = 40}) async {
    final byOrg = <String, List<Map<String, dynamic>>>{};

    Future<List<dynamic>> fetchPage(int page) async {
      final body = await _get('$_api?page=$page&limit=100&org=1');
      final m = Map<String, dynamic>.from(jsonDecode(body) as Map);
      return (m['govtJobs'] as List?) ?? const [];
    }

    // প্রথম পেজ থেকে মোট সংখ্যা জেনে বাকি পেজ একসাথে (batch ধরে) আনি —
    // একটার পর একটা আনলে ধীর নেটে অনেক মিনিট লেগে যেত।
    final firstBody = await _get('$_api?page=1&limit=100&org=1');
    final firstMap = Map<String, dynamic>.from(jsonDecode(firstBody) as Map);
    final total = (firstMap['count'] as num?)?.toInt() ?? 0;
    final firstList = (firstMap['govtJobs'] as List?) ?? const [];
    final pageSize = firstList.isEmpty ? 20 : firstList.length;
    var pages = total > 0 ? (total / pageSize).ceil() : 1;
    if (pages > maxPages) pages = maxPages;
    if (pages < 1) pages = 1;

    final allLists = <List<dynamic>>[firstList];
    const batch = 5;
    for (var start = 2; start <= pages; start += batch) {
      final end = start + batch - 1 > pages ? pages : start + batch - 1;
      final results = await Future.wait([
        for (var p = start; p <= end; p++) fetchPage(p),
      ]);
      allLists.addAll(results);
    }

    for (final list in allLists) {
      for (final e in list) {
        final job = Map<String, dynamic>.from(e as Map);
        final orgKey =
            '${job['organization_id'] ?? ''}|${job['org_name'] ?? ''}';
        byOrg.putIfAbsent(orgKey, () => []).add(job);
      }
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

  /// বিজ্ঞপ্তি ফাইলের সম্ভাব্য ঠিকানা, অগ্রাধিকার-ক্রমে, ডুপ্লিকেট ছাড়া।
  static List<String> advertisementCandidates(String path) {
    final p = path.replaceFirst(RegExp(r'^/+'), '');
    final noPublic = p.replaceFirst(RegExp(r'^public/'), '');
    return <String>{
      '$_site/media/$p',
      '$_site/media/$noPublic',
      '$_site/$noPublic',
      '$_site/$p',
      '$_site/storage/$noPublic',
      '$_site/files/$noPublic',
      '$_site/api/v1/$noPublic',
    }.toList();
  }

  /// PDF ঠিকানা যাচাই করে মোট file size-সহ ফেরত দেয় (range উত্তরের
  /// content-range থেকে; না মিললে size null)। size দিয়ে একই
  /// বিজ্ঞপ্তির আলাদা নামের file চেনা যায় — সংখ্যাগরিষ্ঠ বাছাইয়ে লাগে।
  Future<({bool ok, int? size})> _pdfUrlInfo(String u) async {
    try {
      final r = await http.get(Uri.parse(u), headers: {
        'user-agent': _ua,
        'range': 'bytes=0-1023',
      }).timeout(const Duration(seconds: 6));
      final ct = (r.headers['content-type'] ?? '').toLowerCase();
      final magic = r.bodyBytes.length >= 4 &&
          String.fromCharCodes(r.bodyBytes.take(4)) == '%PDF';
      final ok = (r.statusCode == 200 || r.statusCode == 206) &&
          (magic || ct.contains('pdf') || ct.contains('octet-stream'));
      int? size;
      final range = r.headers['content-range'] ?? '';
      final slash = range.lastIndexOf('/');
      if (slash >= 0) size = int.tryParse(range.substring(slash + 1).trim());
      size ??= r.statusCode == 200
          ? int.tryParse(r.headers['content-length'] ?? '')
          : null;
      return (ok: ok, size: size);
    } catch (_) {
      return (ok: false, size: null);
    }
  }

  /// একটি পদের বিজ্ঞপ্তি PDF-এর লিংক ও file size (বিস্তারিত API থেকে)।
  Future<({String url, int? size})?> _fetchAdvertisementInfo(
      int primaryId) async {
    if (primaryId == 0) return null;
    try {
      final body = await _get(
        '$_site/api/v1/govt-jobs/public-details?id=$primaryId',
        timeout: const Duration(seconds: 15),
        retries: 1,
      );
      final m = Map<String, dynamic>.from(jsonDecode(body) as Map);
      final details = Map<String, dynamic>.from((m['details'] as Map?) ?? {});
      final path = (details['advertisement_file'] ?? '').toString().trim();
      if (path.isEmpty) return null;
      if (path.startsWith('http://') || path.startsWith('https://')) {
        final info = await _pdfUrlInfo(path);
        return (url: path, size: info.size);
      }
      final candidates = advertisementCandidates(path);
      // সব ঠিকানা একসাথে পরীক্ষা হয় — একে একে নয়, তাই অপেক্ষা কমে।
      // ফলাফল থেকে আগের অগ্রাধিকার-ক্রমেই প্রথম সফলটা নেওয়া হয়।
      final results = await Future.wait([
        for (final u in candidates) _pdfUrlInfo(u),
      ]);
      for (var i = 0; i < candidates.length; i++) {
        if (results[i].ok) {
          return (url: candidates[i], size: results[i].size);
        }
      }
      return (url: candidates.first, size: null);
    } catch (_) {
      return null;
    }
  }

  /// সার্কুলারের বিজ্ঞপ্তি PDF-এর লিংক খোঁজে (বিস্তারিত API থেকে)।
  Future<String?> fetchAdvertisementUrl(int primaryId) async =>
      (await _fetchAdvertisementInfo(primaryId))?.url;

  /// সংখ্যাগরিষ্ঠ file বাছাই: একই size-এর file একই বিজ্ঞপ্তি ধরা হয়
  /// (নাম আলাদা হলেও)। সবচেয়ে বেশি পদের সাথে মেলা file-টাই আসল;
  /// সমান হলে আগেরটাই থাকে। size না জানলে ঠিকানা দিয়েই মিল ধরা হয়।
  static String? majorityAdvertisementUrl(
      List<({String url, int? size})?> infos) {
    final counts = <String, int>{};
    final firstUrl = <String, String>{};
    for (final info in infos) {
      if (info == null) continue;
      final key = info.size != null ? 's${info.size}' : 'u${info.url}';
      counts[key] = (counts[key] ?? 0) + 1;
      firstUrl.putIfAbsent(key, () => info.url);
    }
    String? bestKey;
    var bestCount = 0;
    for (final info in infos) {
      if (info == null) continue;
      final key = info.size != null ? 's${info.size}' : 'u${info.url}';
      if ((counts[key] ?? 0) > bestCount) {
        bestCount = counts[key]!;
        bestKey = key;
      }
    }
    return bestKey == null ? null : firstUrl[bestKey];
  }

  /// সার্কুলারের আসল বিজ্ঞপ্তি PDF: প্রথম পদেই থামা নয় — প্রথম
  /// ৫ পদের file একসাথে এনে সংখ্যাগরিষ্ঠটাই খোলা হয়। Teletalk-এ
  /// কোনো এক পদের file ভুল বসানো থাকলে (Tax Zone-8-এ সেনাবাহিনীর
  /// PDF বসানো ছিল) সেটা এতে ধরা পড়ে। কিছুই না মিললে null।
  Future<String?> fetchMajorityAdvertisementUrl(List<int> primaryIds) async {
    final ids = <int>{
      for (final id in primaryIds)
        if (id != 0) id,
    }.take(5).toList();
    if (ids.isEmpty) return null;
    if (ids.length == 1) return fetchAdvertisementUrl(ids.first);
    final infos = await Future.wait(ids.map(_fetchAdvertisementInfo));
    return majorityAdvertisementUrl(infos);
  }


  /// জেলার বাংলা নাম (কার্ডের সতর্কতায় দেখানোর জন্য)।
  static const districtBn = <String, String>{
    'Bagerhat': 'বাগেরহাট', 'Bandarban': 'বান্দরবান', 'Barguna': 'বরগুনা',
    'Barishal': 'বরিশাল', 'Bhola': 'ভোলা', 'Bogura': 'বগুড়া',
    'Brahmanbaria': 'ব্রাহ্মণবাড়িয়া', 'Chandpur': 'চাঁদপুর',
    'Chapai Nawabganj': 'চাঁপাইনবাবগঞ্জ', 'Chattogram': 'চট্টগ্রাম',
    'Chuadanga': 'চুয়াডাঙ্গা', "Cox's Bazar": 'কক্সবাজার',
    'Cumilla': 'কুমিল্লা', 'Dhaka': 'ঢাকা', 'Dinajpur': 'দিনাজপুর',
    'Faridpur': 'ফরিদপুর', 'Feni': 'ফেনী', 'Gaibandha': 'গাইবান্ধা',
    'Gazipur': 'গাজীপুর', 'Gopalganj': 'গোপালগঞ্জ', 'Habiganj': 'হবিগঞ্জ',
    'Jamalpur': 'জামালপুর', 'Jashore': 'যশোর', 'Jhalakathi': 'ঝালকাঠি',
    'Jhenaidah': 'ঝিনাইদহ', 'Joypurhat': 'জয়পুরহাট',
    'Khagrachhari': 'খাগড়াছড়ি', 'Khulna': 'খুলনা',
    'Kishoreganj': 'কিশোরগঞ্জ', 'Kurigram': 'কুড়িগ্রাম',
    'Kushtia': 'কুষ্টিয়া', 'Lakshmipur': 'লক্ষ্মীপুর',
    'Lalmonirhat': 'লালমনিরহাট', 'Madaripur': 'মাদারীপুর',
    'Magura': 'মাগুরা', 'Manikganj': 'মানিকগঞ্জ', 'Meherpur': 'মেহেরপুর',
    'Moulvibazar': 'মৌলভীবাজার', 'Munshiganj': 'মুন্সীগঞ্জ',
    'Mymensingh': 'ময়মনসিংহ', 'Naogaon': 'নওগাঁ', 'Narail': 'নড়াইল',
    'Narayanganj': 'নারায়ণগঞ্জ', 'Narsingdi': 'নরসিংদী',
    'Natore': 'নাটোর', 'Netrokona': 'নেত্রকোণা',
    'Nilphamari': 'নীলফামারী', 'Noakhali': 'নোয়াখালী', 'Pabna': 'পাবনা',
    'Panchagarh': 'পঞ্চগড়', 'Patuakhali': 'পটুয়াখালী',
    'Pirojpur': 'পিরোজপুর', 'Rajbari': 'রাজবাড়ী', 'Rajshahi': 'রাজশাহী',
    'Rangamati': 'রাঙামাটি', 'Rangpur': 'রংপুর', 'Satkhira': 'সাতক্ষীরা',
    'Shariatpur': 'শরীয়তপুর', 'Sherpur': 'শেরপুর',
    'Sirajganj': 'সিরাজগঞ্জ', 'Sunamganj': 'সুনামগঞ্জ',
    'Sylhet': 'সিলেট', 'Tangail': 'টাঙ্গাইল', 'Thakurgaon': 'ঠাকুরগাঁও',
  };

  /// প্রতিষ্ঠানের নামে পুরনো/ভিন্ন বানান → প্রমিত জেলার নাম।
  static const _districtAliases = <String, String>{
    'bogra': 'Bogura', 'barisal': 'Barishal', 'chittagong': 'Chattogram',
    'comilla': 'Cumilla', 'jessore': 'Jashore', 'nawabganj': 'Chapai Nawabganj',
    'cox bazar': "Cox's Bazar", 'netrakona': 'Netrokona',
    'laxmipur': 'Lakshmipur', 'moulavi bazar': 'Moulvibazar',
  };

  /// ট্যাক্স জোন অনুযায়ী আবেদনের যোগ্য জেলা (জোনের আওতাভুক্ত জেলা)।
  /// বগুড়া জোন যাচাই করা: বগুড়া, সিরাজগঞ্জ, জয়পুরহাট।
  /// বাকিগুলো বিভাগভিত্তিক আনুমানিক — কার্ডে PDF দেখে নিশ্চিত হতে বলা হয়।
  static const _taxZoneDistricts = <String, List<String>>{
    'Bogura': ['Bogura', 'Sirajganj', 'Joypurhat'],
    'Rajshahi': ['Rajshahi', 'Chapai Nawabganj', 'Natore', 'Naogaon', 'Pabna'],
    'Rangpur': [
      'Rangpur', 'Dinajpur', 'Gaibandha', 'Kurigram', 'Lalmonirhat',
      'Nilphamari', 'Panchagarh', 'Thakurgaon',
    ],
    'Khulna': [
      'Khulna', 'Bagerhat', 'Satkhira', 'Jashore', 'Narail', 'Magura',
      'Jhenaidah', 'Kushtia', 'Chuadanga', 'Meherpur',
    ],
    'Barishal': [
      'Barishal', 'Barguna', 'Bhola', 'Jhalakathi', 'Patuakhali', 'Pirojpur',
    ],
    'Sylhet': ['Sylhet', 'Habiganj', 'Moulvibazar', 'Sunamganj'],
    'Mymensingh': ['Mymensingh', 'Jamalpur', 'Netrokona', 'Sherpur'],
    'Cumilla': [
      'Cumilla', 'Brahmanbaria', 'Chandpur', 'Noakhali', 'Lakshmipur', 'Feni',
    ],
    'Chattogram': [
      'Chattogram', "Cox's Bazar", 'Rangamati', 'Khagrachhari', 'Bandarban',
    ],
    'Dhaka': [
      'Dhaka', 'Manikganj', 'Faridpur', 'Gopalganj', 'Madaripur', 'Rajbari',
      'Shariatpur',
    ],
    'Gazipur': ['Gazipur', 'Tangail', 'Kishoreganj'],
    'Narayanganj': ['Narayanganj', 'Munshiganj', 'Narsingdi'],
  };

  /// প্রতিষ্ঠানের নাম থেকে জেলা বের করা (ইংরেজি/বাংলা/কোড — যেমন
  /// "DC Office Chandpur (DCCHANDPUR)", "Tax Zone- Bogra (TAXBOG)")।
  static String? _districtInOrgName(Circular c) {
    final hay = '${c.orgName} ${c.orgNameBn}'.toLowerCase();
    final squashed = hay.replaceAll(RegExp(r'[^a-z\u0980-\u09FF]'), '');
    // লম্বা নাম আগে মেলাই, যাতে ছোট নাম ভুল করে না ধরে।
    final names = districtBn.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    for (final d in names) {
      if (hay.contains(d.toLowerCase()) ||
          hay.contains(districtBn[d]!) ||
          squashed.contains(d.toLowerCase().replaceAll(RegExp(r"[^a-z]"), ''))) {
        return d;
      }
    }
    for (final e in _districtAliases.entries) {
      if (hay.contains(e.key) ||
          squashed.contains(e.key.replaceAll(' ', ''))) {
        return e.value;
      }
    }
    return null;
  }

  /// বিভাগ অনুযায়ী জেলা (বিভাগীয় কমিশনারের সার্কুলারের জন্য)।
  static const _divisionDistricts = <String, List<String>>{
    'Dhaka': [
      'Dhaka', 'Gazipur', 'Narayanganj', 'Narsingdi', 'Munshiganj',
      'Manikganj', 'Tangail', 'Kishoreganj', 'Faridpur', 'Gopalganj',
      'Madaripur', 'Rajbari', 'Shariatpur',
    ],
    'Chattogram': [
      'Chattogram', "Cox's Bazar", 'Rangamati', 'Khagrachhari', 'Bandarban',
      'Cumilla', 'Brahmanbaria', 'Chandpur', 'Noakhali', 'Lakshmipur',
      'Feni',
    ],
    'Rajshahi': [
      'Rajshahi', 'Chapai Nawabganj', 'Naogaon', 'Natore', 'Bogura',
      'Joypurhat', 'Pabna', 'Sirajganj',
    ],
    'Khulna': [
      'Khulna', 'Bagerhat', 'Satkhira', 'Jashore', 'Narail', 'Magura',
      'Jhenaidah', 'Kushtia', 'Chuadanga', 'Meherpur',
    ],
    'Barishal': [
      'Barishal', 'Barguna', 'Bhola', 'Jhalakathi', 'Patuakhali', 'Pirojpur',
    ],
    'Sylhet': ['Sylhet', 'Habiganj', 'Moulvibazar', 'Sunamganj'],
    'Rangpur': [
      'Rangpur', 'Dinajpur', 'Gaibandha', 'Kurigram', 'Lalmonirhat',
      'Nilphamari', 'Panchagarh', 'Thakurgaon',
    ],
    'Mymensingh': ['Mymensingh', 'Jamalpur', 'Netrokona', 'Sherpur'],
  };

  /// DC অফিস / বিভাগীয় কমিশনার / ট্যাক্স জোনের সার্কুলার হলে যোগ্য
  /// জেলার তালিকা, নইলে null। এই সার্কুলারগুলো শুধু উল্লেখিত
  /// জেলা/বিভাগের স্থায়ী বাসিন্দাদের জন্য খোলা।
  static List<String>? eligibleDistricts(Circular c) {
    final hay = '${c.orgName} ${c.orgNameBn}'.toLowerCase();
    final isDivisional = hay.contains('divisional commissioner') ||
        hay.contains('বিভাগীয় কমিশনার') ||
        hay.contains('বিভাগীয় প্রশাসন');
    final isDc = hay.contains('dc office') ||
        hay.contains('deputy commissioner') ||
        hay.contains('জেলা প্রশাসক') ||
        hay.contains('জেলা প্রশাসন');
    final isTax = hay.contains('tax zone') ||
        hay.contains('taxes zone') ||
        hay.contains('ট্যাক্স জোন') ||
        hay.contains('কর অঞ্চল');
    if (!isDc && !isTax && !isDivisional) return null;
    final district = _districtInOrgName(c);
    if (district == null) return null;
    if (isDivisional) {
      // নামে বিভাগের সদর জেলা থাকে (যেমন রাজশাহী) — সেই বিভাগের সব জেলা।
      // সদর না মিললে ওই জেলা যে বিভাগে পড়ে সেই বিভাগ ধরি।
      final direct = _divisionDistricts[district];
      if (direct != null) return direct;
      for (final e in _divisionDistricts.entries) {
        if (e.value.contains(district)) return e.value;
      }
      return [district];
    }
    if (isDc) return [district];
    return _taxZoneDistricts[district] ?? [district];
  }

  /// প্রোফাইলের স্থায়ী জেলা এই সার্কুলারের যোগ্য জেলায় পড়ে কিনা।
  /// null = জেলা-সীমাবদ্ধ সার্কুলার নয়, অথবা প্রোফাইলে স্থায়ী জেলা দেওয়া নেই।
  static bool? districtEligible(Circular c, ApplicantProfile profile) {
    final eligible = eligibleDistricts(c);
    if (eligible == null) return null;
    final permanent = profile.get('permanentDistrict');
    if (permanent.isEmpty) return null;
    return eligible.any(
        (d) => d.toLowerCase() == permanent.toLowerCase());
  }

  /// স্থানীয় পর্যায়ের সার্কুলার কিনা যার জেলা প্রোফাইলের স্থায়ী
  /// জেলার সাথে মেলে না (মালিকের নিয়ম ২০২৬-১২-২৫: এমন সার্কুলার
  /// শেষ দিন হলেও তালিকার একদম শেষে থাকবে — নিজের জেলার না হলে
  /// কাজে আসে না। লুকানো নয়, শুধু শেষে।)
  ///
  /// প্রতিষ্ঠানের নামে অন্য জেলার নাম থাকলেই স্থানীয় ধরি
  /// (যেমন "Civil Surgeon Office, Sylhet",
  /// "কাস্টমস, এক্সাইজ ও ভ্যাট কমিশনারেট, সিলেট")। তবে জাতীয়
  /// প্রতিষ্ঠান (মন্ত্রণালয়/অধিদপ্তর/বিশ্ববিদ্যালয়/সদর দপ্তর ইত্যাদি)
  /// নামে জেলা থাকলেও সারা দেশের জন্য খোলা, তাই সেগুলো নয়।
  /// প্রোফাইলে স্থায়ী জেলা না থাকলে false (আগের আচরণই থাকবে)।
  static bool isOtherDistrictLocal(Circular c, ApplicantProfile profile) {
    final permanent = profile.get('permanentDistrict');
    if (permanent.isEmpty) return false;
    final district = _districtInOrgName(c);
    if (district == null) return false;
    if (district.toLowerCase() == permanent.toLowerCase()) return false;
    // DC/বিভাগীয়/ট্যাক্স জোনের যোগ্য তালিকায় নিজের জেলা থাকলে
    // সেটা নিজেরই (যেমন বগুড়া ট্যাক্স জোনে জয়পুরহাট)।
    if (districtEligible(c, profile) == true) return false;
    final hay = '${c.orgName} ${c.orgNameBn}'.toLowerCase();
    const nationalMarkers = [
      'ministry', 'মন্ত্রণালয়', 'directorate', 'অধিদপ্তর',
      'university', 'বিশ্ববিদ্যালয়', 'headquarters', 'head office',
      'সদর দপ্তর', 'প্রধান কার্যালয়', 'secretariat', 'সচিবালয়',
      'national', 'জাতীয়', 'bangladesh bank', 'বাংলাদেশ ব্যাংক',
      'election commission', 'নির্বাচন কমিশন',
      'public service commission', 'সরকারি কর্ম কমিশন',
      'anti corruption', 'দুর্নীতি দমন', 'supreme court', 'সুপ্রিম কোর্ট',
      'high court', 'হাইকোর্ট', 'parliament', 'জাতীয় সংসদ',
      'civil aviation', 'বেসামরিক বিমান',
    ];
    for (final m in nationalMarkers) {
      if (hay.contains(m)) return false;
    }
    return true;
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
      // DC অফিস / ট্যাক্স জোন: নিজের স্থায়ী জেলার না হলে
      // "আপনার জন্য" তালিকায় আসবে না (নোটিফিকেশনেও নয়)।
      if (districtEligible(c, profile) == false) continue;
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
        ));
      }
    }
    return out;
  }
}
