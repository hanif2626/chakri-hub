import 'package:flutter/services.dart';

/// টেলিটক আবেদন ফি SMS পেমেন্ট: 16222-তে দুই ধাপের SMS।
/// অনুমতি থাকলে অ্যাপ নিজে পাঠায় ও ফিরতি SMS থেকে PIN/User ID পড়ে।
class SmsPaymentService {
  static const _channel = MethodChannel('jobhub/sms');

  static Future<bool> hasPermissions() async {
    try {
      return await _channel.invokeMethod<bool>('hasPermissions') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> requestPermissions() async {
    try {
      await _channel.invokeMethod('requestPermissions');
    } catch (_) {}
  }

  static Future<List<Map<String, dynamic>>> sims() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('getSims');
      return (raw ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// Teletalk SIM-এর subId খোঁজে; না পেলে null (ডিফল্ট SIM)।
  static Future<int?> teletalkSubId() async {
    for (final sim in await sims()) {
      final carrier = '${sim['carrier']} ${sim['display']}'.toLowerCase();
      if (carrier.contains('teletalk')) {
        return (sim['subId'] as num?)?.toInt();
      }
    }
    return null;
  }

  static Future<bool> send(String body, {int? subId}) async {
    try {
      return await _channel.invokeMethod<bool>('sendSms', {
            'number': '16222',
            'body': body,
            'subId': subId,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// জমে থাকা ফিরতি SMS গুলো নিয়ে খালি করে দেয়।
  static Future<List<String>> drainBodies() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('drainInbox');
      return (raw ?? const [])
          .map((e) => (e as Map)['body']?.toString() ?? '')
          .where((b) => b.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// Applicant's Copy পেজের লেখা থেকে User ID, SMS কীওয়ার্ড ও সময়সীমা।
  static ({String userId, String keyword, String? deadline})? parseApplicantCopy(
      String text) {
    final idMatch = RegExp(r'Your User ID:\s*([A-Z0-9]{6,10})', caseSensitive: false)
            .firstMatch(text) ??
        RegExp(r'User Id\s*:\s*([A-Z0-9]{6,10})', caseSensitive: false)
            .firstMatch(text);
    if (idMatch == null) return null;
    final kwMatch = RegExp(
            r'1st\s*-?\s*SMS Format:\s*([A-Za-z0-9_]+)\s*<space>',
            caseSensitive: false)
        .firstMatch(text);
    final dlMatch = RegExp(r'within\s+([0-9]{4}-[0-9]{2}-[0-9]{2}\s+[0-9:]+)',
            caseSensitive: false)
        .firstMatch(text);
    return (
      userId: idMatch.group(1)!.toUpperCase(),
      keyword: (kwMatch?.group(1) ?? '').toUpperCase(),
      deadline: dlMatch?.group(1),
    );
  }

  /// ফিরতি SMS থেকে PIN ও টাকার পরিমাণ।
  static ({String pin, String? amount})? parsePinSms(String body) {
    final pin = RegExp(r'PIN is\s*([0-9]{6,10})', caseSensitive: false)
        .firstMatch(body);
    if (pin == null) return null;
    final amount = RegExp(r'Tk\.?\s*([0-9]+)', caseSensitive: false)
        .firstMatch(body);
    return (pin: pin.group(1)!, amount: amount?.group(1));
  }

  /// সফল পেমেন্টের SMS থেকে User ID ও Password (ইংরেজি ও বাংলা দুটোই)।
  static ({String userId, String password})? parseSuccessSms(String body) {
    final lower = body.toLowerCase();
    if (!lower.contains('payment completed') &&
        !lower.contains('congrats') &&
        !body.contains('পেমেন্ট সম্পন্ন')) {
      return null;
    }
    final id = RegExp(r'User ID:\s*([A-Z0-9]{6,10})', caseSensitive: false)
            .firstMatch(body) ??
        RegExp(r'ইউজার:\s*([A-Z0-9]{6,10})').firstMatch(body);
    final pw = RegExp(r'Password:\s*([A-Z0-9]{6,12})', caseSensitive: false)
            .firstMatch(body) ??
        RegExp(r'পাসওয়ার্ড:\s*([A-Z0-9]{6,12})').firstMatch(body);
    if (id == null || pw == null) return null;
    return (userId: id.group(1)!.toUpperCase(), password: pw.group(1)!);
  }
}
