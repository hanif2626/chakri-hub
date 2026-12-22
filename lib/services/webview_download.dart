import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// WebView-র ভেতরের Download বাটন (যেমন Teletalk Applicant's Copy
/// পেজের সবুজ Download) থেকে PDF নামানো।
///
/// কেন আলাদা ব্যবস্থা লাগল: webview_flutter-এর Android download
/// listener download URL-টাকে আবার সাধারণ navigation হিসেবেই
/// ফেরত দেয়। navigation-এ navigate বললে একই URL আবার load হয়,
/// আবার download শুরু হয় — পর্দায় কিছুই নামে না, বাটন চাপলে
/// কিছু হচ্ছে না মনে হয়। আর Download বাটনটা form POST হলে
/// navigation request-এ আসেই না।
///
/// তাই দুই স্তরে ধরা হয়:
/// ১. পেজে JS hook — Download লেখা বাটন/লিংকে click পড়লেই
///    form-এর action, method আর ঘরগুলোসহ Dart-এ পাঠিয়ে দেয়।
/// ২. navigation delegate-এ .pdf/download URL আটকে একই পথে নামানো।
/// দুটোতেই WebView-র session cookie সাথে যায়, নইলে Teletalk
/// PDF না দিয়ে login পেজ ফেরত দেয়।
class WebViewDownload {
  static const _ua =
      'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/120 Mobile Safari/537.36';

  /// পেজে বসানোর JS hook। "Download" হুবহু লেখা বাটন, .pdf লিংক
  /// বা download attribute থাকলেই ধরে — উপরের মেনুর
  /// "Download Applicant's Copy" লিংক ধরে না, ওটা পেজে যাওয়ার
  /// লিংক, ফাইল নয়।
  static const hookJs = '''
(function(){
  if (window.__jhDownloadHook) return;
  window.__jhDownloadHook = 1;
  document.addEventListener('click', function(e){
    var t = e.target;
    var el = t && t.closest ? t.closest('a,button,input') : null;
    if (!el) return;
    var txt = ((el.innerText || el.value || '') + '').trim().toLowerCase();
    var href = el.href || (el.getAttribute ? (el.getAttribute('href') || '') : '');
    var lh = href.toLowerCase();
    var isDl = txt === 'download' ||
        lh.indexOf('.pdf') >= 0 ||
        lh.indexOf('download') >= 0 ||
        (el.hasAttribute && el.hasAttribute('download'));
    if (!isDl) return;
    e.preventDefault();
    e.stopPropagation();
    var form = el.form || (el.closest ? el.closest('form') : null);
    var fields = {};
    if (form) {
      try {
        var fd = new FormData(form);
        fd.forEach(function(v, k){ if (typeof v === 'string') fields[k] = v; });
      } catch (_) {}
      if (el.name) fields[el.name] = el.value || '1';
    }
    DownloadFile.postMessage(JSON.stringify({
      url: href || (form ? form.action : location.href),
      method: form ? (form.method || 'get') : 'get',
      fields: fields,
      page: location.href
    }));
  }, true);
})();
''';

  /// পেজের Download বাটন খুঁজে click করার JS — অ্যাপের নিজের
  /// বাটন থেকে ডাকলে hook-ই ধরে নামিয়ে দেবে।
  static const clickDownloadJs = '''
(function(){
  var els = document.querySelectorAll('a,button,input');
  for (var i = 0; i < els.length; i++) {
    var txt = ((els[i].innerText || els[i].value || '') + '').trim().toLowerCase();
    if (txt === 'download') { els[i].click(); return 'clicked'; }
  }
  return 'none';
})()
''';

  /// navigation-এ এই URL এলে পেজ হিসেবে না খুলে ফাইল নামাতে হবে।
  static bool isDownloadUrl(String url) {
    final lower = url.toLowerCase();
    if (lower.contains('.pdf')) return true;
    // appcopy.php?download=1 জাতীয়; কিন্তু applicantcopy.php পেজ
    // নিজে download নয় — ওতে 'download' শব্দটাই নেই।
    return lower.contains('download');
  }

  static bool isPdfBytes(List<int> bytes) =>
      bytes.length >= 5 && String.fromCharCodes(bytes.take(5)) == '%PDF-';

  /// JS hook-এর বার্তা ভাঙা। ভুল বার্তায় null।
  static ({String url, String method, Map<String, String> fields, String page})?
      parseMessage(String message) {
    try {
      final j = jsonDecode(message) as Map<String, dynamic>;
      final url = (j['url'] ?? '').toString();
      if (url.isEmpty) return null;
      final rawFields = j['fields'];
      final fields = <String, String>{};
      if (rawFields is Map) {
        rawFields.forEach((k, v) => fields[k.toString()] = v.toString());
      }
      return (
        url: url,
        method: (j['method'] ?? 'get').toString().toLowerCase(),
        fields: fields,
        page: (j['page'] ?? '').toString(),
      );
    } catch (_) {
      return null;
    }
  }

  static String safeFileName(String base) {
    final cleaned = base.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');
    final trimmed = cleaned.replaceAll(RegExp(r'^_+|_+$'), '');
    return '${trimmed.isEmpty ? 'applicant_copy' : trimmed}.pdf';
  }

  /// cookieসহ PDF নামিয়ে অ্যাপের documents-এ রেখে ফাইল ফেরত দেয়।
  /// সার্ভার PDF না দিলে (session শেষ হলে login পেজ আসে) বাংলা
  /// কারণসহ throw করে — চুপচাপ ব্যর্থ নয়।
  static Future<File> fetchPdf({
    required String url,
    String method = 'get',
    Map<String, String> fields = const {},
    String pageUrl = '',
    required String fileBaseName,
  }) async {
    var uri = Uri.parse(url);
    if (method != 'post' && fields.isNotEmpty) {
      uri = uri.replace(queryParameters: {
        ...uri.queryParameters,
        ...fields,
      });
    }
    final cookies = await WebViewCookieManager().getCookies(domain: uri);
    final headers = <String, String>{
      'user-agent': _ua,
      'accept': 'application/pdf,*/*;q=0.8',
      if (pageUrl.isNotEmpty) 'referer': pageUrl,
      if (cookies.isNotEmpty)
        'cookie': cookies.map((c) => '${c.name}=${c.value}').join('; '),
    };
    final res = method == 'post'
        ? await http
            .post(uri, headers: headers, body: fields)
            .timeout(const Duration(seconds: 40))
        : await http
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 40));
    if (res.statusCode != 200) {
      throw 'সার্ভার ${res.statusCode} দিয়েছে — পেজটা আবার খুলে Download চাপুন';
    }
    if (!isPdfBytes(res.bodyBytes)) {
      throw 'সার্ভার PDF দেয়নি — হয়তো session শেষ। পেজটা reload করে আবার Download চাপুন';
    }
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/${safeFileName(fileBaseName)}');
    await file.writeAsBytes(res.bodyBytes, flush: true);
    return file;
  }
}
