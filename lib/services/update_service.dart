import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// অ্যাপের বর্তমান সংস্করণ (pubspec-এর version-এর সাথে মিলিয়ে রাখুন)।
const appVersion = '1.2.0';

/// Amazon Appstore build কিনা। CI-তে amazon flavor build-এর সময়
/// --dart-define=AMAZON_BUILD=true দেওয়া হয়। Amazon build-এ self-update
/// সম্পূর্ণ বন্ধ — update শুধু Amazon Developer Console দিয়ে যাবে।
/// GitHub build-এ (define ছাড়া) আগের মতোই self-update চলবে।
const amazonBuild = bool.fromEnvironment('AMAZON_BUILD');

/// এই build-এর release নম্বর (GitHub release tag v27 = 27)।
/// প্রতিটি নতুন build-এ এই নম্বর ও pubspec-এর +নম্বর একসাথে বাড়াতে হবে,
/// নাহলে আপডেট পেজ বারবার আসবে।
const appRelease = 93;

/// আপডেট যাচাইয়ের ঠিকানা — GitHub Releases-এর সর্বশেষ রিলিজ।
const updateCheckUrl =
    'https://api.github.com/repos/hanif2626/chakri-hub/releases/latest';

class UpdateInfo {
  final String version;
  final String notes;
  final String apkUrl;
  final int? sizeBytes;
  const UpdateInfo({
    required this.version,
    required this.notes,
    required this.apkUrl,
    this.sizeBytes,
  });
}

class DownloadProgress {
  final int received;
  final int? total;
  final double bytesPerSecond;
  const DownloadProgress(this.received, this.total, this.bytesPerSecond);

  double? get fraction =>
      (total == null || total == 0) ? null : received / total!;
  int? get percent => fraction == null ? null : (fraction! * 100).round();
}

class UpdateService {
  static const _channel = MethodChannel('jobhub/install');

  /// ফোনে ইনস্টল করা আসল versionCode। পড়া না গেলে 0।
  Future<int> _installedVersionCode() async {
    try {
      final v = await _channel
          .invokeMethod<num>('getVersionCode')
          .timeout(const Duration(seconds: 2), onTimeout: () => null);
      return v?.toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// নতুন সংস্করণ আছে কিনা দেখে। যেকোনো ব্যর্থতায় null — অ্যাপ আটকায় না।
  Future<UpdateInfo?> checkForUpdate() async {
    if (amazonBuild) return null;
    try {
      // বর্তমান সংস্করণ = কোডের appRelease ও ফোনে ইনস্টল করা
      // versionCode-এর মধ্যে বড়টা। বাইরে থেকে (Chrome দিয়ে) সর্বশেষ
      // APK ইনস্টল করা থাকলে তার versionCode-ই সর্বশেষ tag-এর সমান,
      // তাই আপডেট পেজ আর আসবে না — appRelease বসাতে ভুল হলেও নয়।
      final installed = await _installedVersionCode();
      final current = installed > appRelease ? installed : appRelease;
      final res = await http.get(Uri.parse(updateCheckUrl), headers: {
        'accept': 'application/vnd.github+json',
        'user-agent': 'JobHub/$appVersion',
        // পুরনো ক্যাশ করা উত্তর যাতে না আসে।
        'cache-control': 'no-cache',
      }).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      final m = Map<String, dynamic>.from(jsonDecode(res.body) as Map);
      final tag = (m['tag_name'] ?? '').toString().replaceFirst('v', '');
      final tagNum = int.tryParse(tag);
      if (tagNum == null || tagNum <= current) return null;
      final assets = (m['assets'] as List?) ?? const [];
      for (final a in assets) {
        final asset = Map<String, dynamic>.from(a as Map);
        final name = (asset['name'] ?? '').toString().toLowerCase();
        if (name.endsWith('.apk')) {
          return UpdateInfo(
            version: tag,
            notes: (m['body'] ?? '').toString().trim(),
            apkUrl: (asset['browser_download_url'] ?? '').toString(),
            sizeBytes: (asset['size'] as num?)?.toInt(),
          );
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static bool isNewer(String candidate, String current) {
    List<int> parts(String v) =>
        v.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    final a = parts(candidate), b = parts(current);
    for (var i = 0; i < 3; i++) {
      final x = i < a.length ? a[i] : 0;
      final y = i < b.length ? b[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }

  /// APK ডাউনলোড করে অগ্রগতি জানায়; শেষে ফাইলের পাথ দেয়।
  Stream<DownloadProgress> downloadApk(UpdateInfo info,
      {required void Function(String path) onDone}) async* {
    if (amazonBuild) {
      throw Exception('Amazon build-এ self-update বন্ধ');
    }
    final dir = await getApplicationCacheDirectory();
    final file = File('${dir.path}/jobhub-update.apk');
    final client = http.Client();
    try {
      final request = http.Request('GET', Uri.parse(info.apkUrl));
      final response =
          await client.send(request).timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode}');
      }
      final total = response.contentLength ?? info.sizeBytes;
      final sink = file.openWrite();
      var received = 0;
      final watch = Stopwatch()..start();
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        final secs = watch.elapsedMilliseconds / 1000;
        yield DownloadProgress(
            received, total, secs > 0 ? received / secs : 0);
      }
      await sink.close();
      onDone(file.path);
    } finally {
      client.close();
    }
  }
}
