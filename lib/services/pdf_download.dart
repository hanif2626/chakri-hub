import 'package:http/http.dart' as http;

/// PDF নামানো — কিছু সরকারি সার্ভার (যেমন বাংলাদেশ ব্যাংক) সাধারণ
/// অ্যাপ-request-এ PDF না দিয়ে HTML "Request Rejected" পেজ দেয়।
/// তাই browser-এর মতো header + একই সাইটের referer পাঠানো হয়, আর
/// তাতেও HTML এলে আগে সাইটের মূল পেজ খুলে cookie নিয়ে আবার
/// চেষ্টা করা হয়। তবু না হলে সৎ বার্তা — "পিডিএফ নেই" নয়।
class PdfDownload {
  static const _ua =
      'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/120 Mobile Safari/537.36';

  static Map<String, String> _headers(Uri uri, {String? cookie}) => {
        'user-agent': _ua,
        'accept': 'application/pdf,*/*;q=0.8',
        'accept-language': 'en-US,en;q=0.9,bn;q=0.8',
        'referer': '${uri.scheme}://${uri.host}/',
        if (cookie != null && cookie.isNotEmpty) 'cookie': cookie,
      };

  static bool _isPdf(List<int> bytes) =>
      bytes.length >= 5 && String.fromCharCodes(bytes.take(5)) == '%PDF-';

  /// PDF-এর bytes ফেরত দেয়; না পেলে বাংলা কারণসহ throw করে।
  static Future<List<int>> fetch(
    String url, {
    void Function(double progress)? onProgress,
  }) async {
    final uri = Uri.parse(url);
    final client = http.Client();
    try {
      var bytes = await _tryFetch(client, uri, null, onProgress);
      if (bytes != null) return bytes;
      // Cookie warm-up: মূল পেজ খুলে set-cookie ধরে আবার চেষ্টা।
      final cookie = await _warmUpCookie(client, uri);
      bytes = await _tryFetch(client, uri, cookie, onProgress);
      if (bytes != null) return bytes;
      throw 'সার্ভার অ্যাপে পিডিএফ দিচ্ছে না — নিচের বোতামে ব্রাউজারে খুলুন';
    } finally {
      client.close();
    }
  }

  static Future<List<int>?> _tryFetch(
    http.Client client,
    Uri uri,
    String? cookie,
    void Function(double progress)? onProgress,
  ) async {
    final req = http.Request('GET', uri)..headers.addAll(_headers(uri, cookie: cookie));
    final res = await client.send(req).timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) {
      await res.stream.drain<void>().catchError((_) {});
      return null;
    }
    final total = res.contentLength ?? 0;
    final bytes = <int>[];
    await for (final chunk in res.stream.timeout(const Duration(seconds: 60))) {
      bytes.addAll(chunk);
      if (bytes.length >= 5 && !_isPdf(bytes)) return null; // HTML rejection
      if (total > 0) onProgress?.call(bytes.length / total);
    }
    return _isPdf(bytes) && bytes.length >= 100 ? bytes : null;
  }

  static Future<String?> _warmUpCookie(http.Client client, Uri uri) async {
    try {
      final home = Uri(scheme: uri.scheme, host: uri.host, path: '/');
      final req = http.Request('GET', home)
        ..headers.addAll(_headers(uri))
        ..headers['accept'] = 'text/html,application/xhtml+xml,*/*;q=0.8';
      final res = await client.send(req).timeout(const Duration(seconds: 20));
      await res.stream.drain<void>().catchError((_) {});
      final setCookie = res.headers['set-cookie'];
      if (setCookie == null || setCookie.isEmpty) return null;
      // প্রতিটি cookie-র শুধু name=value অংশ নেওয়া হয়।
      final pairs = <String>[];
      for (final part in setCookie.split(RegExp(r',(?=[^;]+?=)'))) {
        final first = part.split(';').first.trim();
        if (first.contains('=')) pairs.add(first);
      }
      return pairs.isEmpty ? null : pairs.join('; ');
    } catch (_) {
      return null;
    }
  }
}
