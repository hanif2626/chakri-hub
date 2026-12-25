import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// অ্যাপের বর্তমান সংস্করণ (pubspec-এর version-এর সাথে মিলিয়ে রাখুন)।
const appVersion = '1.2.3';

/// Amazon Appstore build কিনা। CI-তে amazon flavor build-এর সময়
/// --dart-define=AMAZON_BUILD=true দেওয়া হয়। Amazon build-এ self-update
/// সম্পূর্ণ বন্ধ — update শুধু Amazon Developer Console দিয়ে যাবে।
/// GitHub build-এ (define ছাড়া) আগের মতোই self-update চলবে।
const amazonBuild = bool.fromEnvironment('AMAZON_BUILD');

/// এই build-এর release নম্বর (GitHub release tag v111 = 111)।
/// ফোনে ইনস্টল করা versionCode থেকেই আসল release নম্বর পাওয়া
/// যায় (নিচে normalizeVersionCode দেখুন)। tag (CI run_number)
/// আর pubspec-এর +নম্বর একই হতে হবে — নইলে সর্বশেষটা ইনস্টল
/// থাকলেও update পর্দা আবার আসে (আগে tag v123 কিন্তু
/// versionCode 2122 ছিল, সেটাই হয়েছিল)। এই build-এ দুটোই
/// 124। স্থায়ী সমাধান workflow-তে --build-number=run_number,
/// সেটা workflow permission ছাড়া বসানো যায়নি। এই ধ্রুবক
/// fallback — pubspec-এর +নম্বরের সাথে মিলিয়ে রাখতে হবে।
const appRelease = 124;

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

  /// ইনস্টল করা versionCode থেকে release নম্বর বের করে।
  ///
  /// --split-per-abi build-এ Flutter versionCode-এর সাথে
  /// 1000 * ABI নম্বর যোগ করে (arm64-v8a = 2), তাই release 108-এর
  /// APK-র versionCode হয় 2108, 108 নয়। এই offset বাদ না দিয়ে
  /// সরাসরি GitHub tag-এর (108) সাথে তুলনা করলেই 2108 > 108 হয়ে
  /// আপডেট পেজ কখনোই আসে না — এটাই ছিল আসল bug।
  static int normalizeVersionCode(int installed) =>
      installed >= 1000 ? installed % 1000 : installed;

  /// বর্তমান release নম্বর: ইনস্টল করা APK থেকে পাওয়া নম্বর ও
  /// কোডের appRelease-এর মধ্যে বড়টা।
  static int currentRelease(int installed) {
    final normalized = normalizeVersionCode(installed);
    return normalized > appRelease ? normalized : appRelease;
  }

  /// Release-এর asset তালিকা থেকে GitHub flavor-এর APK বাছে।
  /// Amazon flavor-এর APK কখনোই নয় — ওটাতে self-update বন্ধ,
  /// ভুল করে ওটা ইনস্টল হলে আপডেট পেজ আর কখনো আসবে না।
  /// (API তালিকায় amazon asset-টাই আগে আসে।)
  static String? pickApkAssetName(List<String> names) {
    for (final name in names) {
      if (name.toLowerCase() == 'chakrihub-arm64.apk') return name;
    }
    for (final name in names) {
      final lower = name.toLowerCase();
      if (lower.endsWith('.apk') && !lower.contains('amazon')) return name;
    }
    return null;
  }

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
      // বর্তমান release = ইনস্টল করা versionCode থেকে ABI offset
      // বাদ দেওয়া নম্বর (2108 -> 108) ও appRelease-এর বড়টা।
      final installed = await _installedVersionCode();
      final current = currentRelease(installed);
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
      final parsed = [
        for (final a in assets) Map<String, dynamic>.from(a as Map),
      ];
      final picked = pickApkAssetName([
        for (final asset in parsed) (asset['name'] ?? '').toString(),
      ]);
      if (picked == null) return null;
      final asset = parsed.firstWhere(
        (a) => (a['name'] ?? '').toString() == picked,
      );
      return UpdateInfo(
        version: tag,
        notes: (m['body'] ?? '').toString().trim(),
        apkUrl: (asset['browser_download_url'] ?? '').toString(),
        sizeBytes: (asset['size'] as num?)?.toInt(),
      );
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
