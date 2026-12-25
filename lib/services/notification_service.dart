import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../models/models.dart';
import '../utils/bn.dart';
import 'circular_check_service.dart';

/// লোকাল নোটিফিকেশন: নতুন সার্কুলার এলে জানিয়ে দেয়।
/// নোটিফিকেশনে চাপ দিলে payload [tappedPayload]-এ আসে; অ্যাপ বন্ধ থাকা
/// অবস্থায় নোটিফিকেশন থেকে খুললে payload [launchPayload]-এ থাকে।
/// নোটিফিকেশন payload থেকে পাওয়া সার্কুলারের পরিচয়।
/// পদগুলোর primaryId-ও থাকে, তাই অ্যাপের তালিকায় সার্কুলারটা
/// না থাকলেও (মেয়াদ শেষ/লোড হয়নি) চাপ দিলে সরাসরি PDF খোলে।
class CircularNotificationPayload {
  final String id;
  final String org;
  final List<int> primaryIds;
  const CircularNotificationPayload(this.id, this.org, this.primaryIds);
}

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const channelId = 'circular_alerts';
  static const _summaryId = 424242;

  /// নোটিফিকেশনে চাপ পড়লে এখানে payload আসে।
  static final ValueNotifier<String?> tappedPayload = ValueNotifier(null);

  /// প্রতিটা চাপে বাড়ে — একই নোটিফিকেশন আবার চাপলেও যাতে
  /// listener আবার চলে (একই payload হলে ValueNotifier চুপ থাকে)।
  static final ValueNotifier<int> tappedSeq = ValueNotifier(0);

  /// সার্কুলার নোটিফিকেশনের payload বানায়: পরিচয় + প্রতিষ্ঠান +
  /// পদগুলোর primaryId (সংখ্যাগরিষ্ঠ PDF খোঁজার জন্য)।
  static String circularPayload(Circular c) {
    final ids = [
      for (final d in c.designations)
        if (d.primaryId != 0) d.primaryId
    ].take(10).join(',');
    return 'circular-pdf:${Uri.encodeComponent(c.id)}'
        '|${Uri.encodeComponent(c.org)}|$ids';
  }

  /// payload পড়ে; পুরনো `circular:<id>` আকারও চলে।
  static CircularNotificationPayload? parseCircularPayload(String? payload) {
    if (payload == null) return null;
    if (payload.startsWith('circular-pdf:')) {
      final parts = payload.substring('circular-pdf:'.length).split('|');
      if (parts.isEmpty || parts.first.isEmpty) return null;
      final ids = parts.length > 2
          ? parts[2]
              .split(',')
              .map(int.tryParse)
              .whereType<int>()
              .where((id) => id != 0)
              .toList()
          : <int>[];
      return CircularNotificationPayload(
        Uri.decodeComponent(parts.first),
        parts.length > 1 ? Uri.decodeComponent(parts[1]) : '',
        ids,
      );
    }
    if (payload.startsWith('circular:')) {
      final id = payload.substring('circular:'.length);
      if (id.isEmpty) return null;
      return CircularNotificationPayload(id, '', const []);
    }
    return null;
  }

  /// নোটিফিকেশন থেকে অ্যাপ চালু হলে সেই payload।
  static String? launchPayload;

  static bool _initialized = false;
  static Future<void>? _initFuture;

  /// একসাথে অনেক জায়গা থেকে ডাকলেও একবারই চলবে; সবাই একই
  /// Future-এর জন্য অপেক্ষা করবে (launch payload হারাবে না)।
  static Future<void> initialize() {
    if (_initialized) return Future.value();
    return _initFuture ??= _initialize().catchError((Object e) {
      _initFuture = null;
      throw e;
    });
  }

  static Future<void> _initialize() async {
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@drawable/ic_notification'),
    );
    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (response) {
        tappedPayload.value = response.payload;
        tappedSeq.value++;
      },
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      launchPayload = launch!.notificationResponse?.payload;
    }
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    // Permission এখানে চাওয়া হয় না — প্রথমবার অ্যাপ খোলার সময়
    // onboarding-এ একবারই নেওয়া হয়, বারবার নয় (মালিকের নির্দেশ)।
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        channelId,
        'নতুন সার্কুলার',
        description: 'নতুন সার্কুলার এলে তার খবর',
        importance: Importance.high,
      ),
    );
    _initialized = true;
  }

  static NotificationDetails _details(String bigText) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        'নতুন সার্কুলার',
        channelDescription: 'নতুন সার্কুলার এলে তার খবর',
        importance: Importance.high,
        priority: Priority.high,
        styleInformation: BigTextStyleInformation(bigText),
      ),
    );
  }

  /// স্থিতিশীল নোটিফিকেশন ID — একই সার্কুলারের নোটিফিকেশন আবার এলে
  /// আগেরটাই বদলে যাবে, জমা হবে না।
  static int stableId(String key) {
    var hash = 0x811c9dc5;
    for (final unit in key.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }

  /// সাধারণ নোটিফিকেশন (অ্যাডমিট/পরীক্ষার নোটিশ ইত্যাদি)।
  static Future<void> show(
      {required String title, required String body, String? payload}) async {
    await _plugin.show(
      id: stableId('$title$body'),
      title: title,
      body: body,
      notificationDetails: _details(body),
      payload: payload,
    );
  }

  static String _deadlineLine(Circular c) =>
      c.deadline == null ? '' : '\nশেষ তারিখ: ${bnDate(c.deadline)}';

  /// একটি সার্কুলারের নোটিফিকেশন।
  static Future<void> showCircular(NewCircularHit hit) async {
    final c = hit.circular;
    final posts = hit.newDesignations.map((d) => d.title).join(', ');
    final body = '$posts — ${c.org}${_deadlineLine(c)}';
    await _plugin.show(
      id: stableId(c.id),
      title: 'নতুন সার্কুলার এসেছে',
      body: body,
      notificationDetails: _details(body),
      payload: circularPayload(c),
    );
  }

  /// একাধিক নতুন সার্কুলার একসাথে এলে একটি সারাংশ নোটিফিকেশন (স্প্যাম নয়)।
  static Future<void> showSummary(List<NewCircularHit> hits) async {
    final orgs = hits.map((h) => h.circular.org).toSet().join(', ');
    final body =
        '${bnNum(hits.length)}টি নতুন সার্কুলার এসেছে: $orgs';
    await _plugin.show(
      id: _summaryId,
      title: 'নতুন সার্কুলার এসেছে',
      body: body,
      notificationDetails: _details(body),
      payload: 'circulars',
    );
  }

  /// পরীক্ষামূলক নোটিফিকেশন (Settings থেকে) — ব্যর্থ হলে আসল
  /// ভুলটা উপরে উঠে যাবে, নীরব ব্যর্থতা নয়।
  static Future<void> showTest() async {
    await initialize();
    await _plugin.show(
      id: stableId('jobhub-test-notification'),
      title: 'Job Hub পরীক্ষামূলক নোটিফিকেশন',
      body: 'নোটিফিকেশন ঠিকমতো কাজ করছে ✅ নতুন সার্কুলার এলেও এভাবেই খবর পাবেন।',
      notificationDetails: _details('নোটিফিকেশন ঠিকমতো কাজ করছে ✅'),
      payload: 'home',
    );
  }

  /// নতুন সার্কুলারগুলোর নোটিফিকেশন দেখায়: অল্প হলে প্রতিটার
  /// আলাদা নোটিফিকেশন (চাপ দিলে সেই সার্কুলারেরই PDF খুলবে),
  /// অনেক হলে একটি সারাংশ (চাপ দিলে হোমের তালিকা)।
  static Future<void> showHits(List<NewCircularHit> hits) async {
    if (hits.isEmpty) return;
    await initialize();
    if (hits.length <= 3) {
      for (final hit in hits) {
        await showCircular(hit);
      }
    } else {
      await showSummary(hits);
    }
  }
}
