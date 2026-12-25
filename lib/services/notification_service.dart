import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../models/models.dart';
import '../utils/bn.dart';
import 'circular_check_service.dart';

/// লোকাল নোটিফিকেশন: নতুন সার্কুলার এলে জানিয়ে দেয়।
/// নোটিফিকেশনে চাপ দিলে payload [tappedPayload]-এ আসে; অ্যাপ বন্ধ থাকা
/// অবস্থায় নোটিফিকেশন থেকে খুললে payload [launchPayload]-এ থাকে।
class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const channelId = 'circular_alerts';
  static const _summaryId = 424242;

  /// নোটিফিকেশনে চাপ পড়লে এখানে payload আসে (`circular:<id>` বা `circulars`)।
  static final ValueNotifier<String?> tappedPayload = ValueNotifier(null);

  /// নোটিফিকেশন থেকে অ্যাপ চালু হলে সেই payload।
  static String? launchPayload;

  static bool _initialized = false;

  static Future<void> initialize() async {
    if (_initialized) return;
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@drawable/ic_notification'),
    );
    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (response) {
        tappedPayload.value = response.payload;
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
      payload: 'circular:${c.id}',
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
      payload: 'circulars',
    );
  }

  /// নতুন সার্কুলারগুলোর নোটিফিকেশন দেখায়: একটি হলে সরাসরি সেটির,
  /// একাধিক হলে একটি সারাংশ।
  static Future<void> showHits(List<NewCircularHit> hits) async {
    if (hits.isEmpty) return;
    await initialize();
    if (hits.length == 1) {
      await showCircular(hits.first);
    } else {
      await showSummary(hits);
    }
  }
}
