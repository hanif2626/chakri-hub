import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// ট্র্যাকার থেকে এক চাপে অ্যাডমিট কার্ড পেজ — সেভ করা User ID/Password
/// দেখানো থাকে, PDF নামলে অ্যাপেই খোলে ও শেয়ার করা যায়।
class AdmitScreen extends StatefulWidget {
  final String org;
  final String post;
  final String applyUrl;
  final String? userId;
  final String? password;

  /// true হলে অ্যাডমিটের বদলে Applied Form (Applicant's Copy) পেজ।
  final bool appliedForm;
  const AdmitScreen({
    super.key,
    required this.org,
    required this.post,
    required this.applyUrl,
    this.userId,
    this.password,
    this.appliedForm = false,
  });

  @override
  State<AdmitScreen> createState() => _AdmitScreenState();
}

class _AdmitScreenState extends State<AdmitScreen> {
  late final WebViewController _web;
  String? _pdfPath;
  bool _downloading = false;

  /// Teletalk-এ Applicant's Copy-র লগইন পেজ `/appcopy/` নয় —
  /// আসল ঠিকানা `options/plog.php` (যেমন cnp/ntrca.teletalk.com.bd),
  /// আর অ্যাডমিট `admitcard/index.php`। প্রতিষ্ঠানভেদে সামনে
  /// সাব-ফোল্ডার থাকতে পারে (যেমন bpsc-তে `bcs47/options/plog.php`),
  /// তাই হোমপেজের আসল লিংক পড়ে নেওয়া হয়, না পেলে এই ধাঁচ।
  String get _basePath {
    final uri = Uri.tryParse(widget.applyUrl);
    if (uri == null) return '';
    final segs = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segs.isNotEmpty && segs.last.contains('.')) segs.removeLast();
    // applyUrl-এ সরাসরি options/admitcard থাকলে সেটুকু বাদ।
    final cut = segs.indexWhere(
        (s) => s == 'options' || s == 'admitcard' || s == 'appcopy');
    final keep = cut >= 0 ? segs.sublist(0, cut) : segs;
    return keep.isEmpty ? '' : '/${keep.join('/')}';
  }

  List<String> get _candidates {
    final uri = Uri.tryParse(widget.applyUrl);
    if (uri == null || uri.host.isEmpty) return [widget.applyUrl];
    final origin = 'https://${uri.host}';
    final paths = widget.appliedForm
        ? [
            '$_basePath/options/plog.php',
            '/options/plog.php',
            '$_basePath/options/',
          ]
        : [
            '$_basePath/admitcard/index.php',
            '$_basePath/admitcard/',
            '/admitcard/index.php',
            '/admitcard/',
          ];
    return paths.map((p) => '$origin$p').toSet().toList();
  }

  /// হোমপেজের HTML থেকে "Download Applicant's Copy" / "Admit Card"
  /// লিংকের আসল href বের করে — প্রতিষ্ঠানের নিজের দেওয়া ঠিকানাই সেরা।
  Future<String?> _linkFromHome() async {
    final uri = Uri.tryParse(widget.applyUrl);
    if (uri == null || uri.host.isEmpty) return null;
    final origin = 'https://${uri.host}';
    for (final home in {'$origin$_basePath/', '$origin/'}) {
      try {
        final res = await http.get(Uri.parse(home), headers: {
          'user-agent':
              'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/120 Mobile Safari/537.36',
        }).timeout(const Duration(seconds: 15));
        if (res.statusCode != 200) continue;
        final html = res.body;
        final anchor = RegExp(
          r'''<a[^>]+href\s*=\s*["']([^"']+)["'][^>]*>(.*?)</a>''',
          caseSensitive: false,
          dotAll: true,
        );
        for (final m in anchor.allMatches(html)) {
          final href = m.group(1) ?? '';
          final text = (m.group(2) ?? '')
              .replaceAll(RegExp(r'<[^>]*>'), ' ')
              .toLowerCase();
          final hit = widget.appliedForm
              ? (text.contains('applicant') ||
                  href.toLowerCase().contains('plog') ||
                  href.toLowerCase().contains('appcopy'))
              : (text.contains('admit') ||
                  href.toLowerCase().contains('admitcard'));
          if (!hit || href.startsWith('#') || href.startsWith('javascript')) {
            continue;
          }
          return Uri.parse(home).resolve(href).toString();
        }
      } catch (_) {}
    }
    return null;
  }

  /// প্রার্থী ঠিকানাগুলো যাচাই করে যেটা সত্যিই খোলে (404 নয়,
  /// User ID/Password ঘর আছে) সেটাই বেছে নেয়।
  Future<String> _resolveUrl() async {
    final fromHome = await _linkFromHome();
    final all = <String>[
      if (fromHome != null) fromHome,
      ..._candidates,
    ];
    for (final url in all.toSet()) {
      try {
        final res = await http.get(Uri.parse(url), headers: {
          'user-agent':
              'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/120 Mobile Safari/537.36',
        }).timeout(const Duration(seconds: 15));
        final body = res.body.toLowerCase();
        if (res.statusCode == 200 &&
            !body.contains('404 not found') &&
            (body.contains('user id') ||
                body.contains('password') ||
                body.contains('applicant') ||
                body.contains('admit'))) {
          return url;
        }
      } catch (_) {}
    }
    return all.first;
  }

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) => _autofill(),
        onNavigationRequest: (request) {
          final url = request.url.toLowerCase();
          if (url.contains('.pdf') || url.contains('download')) {
            _downloadPdf(request.url);
            return NavigationDecision.prevent;
          }
          return NavigationDecision.navigate;
        },
      ));
    _resolveUrl().then((url) {
      if (mounted) _web.loadRequest(Uri.parse(url));
    });
  }

  Future<void> _autofill() async {
    final uid = widget.userId ?? '';
    final pass = widget.password ?? '';
    if (uid.isEmpty && pass.isEmpty) return;
    await _web.runJavaScript(
      "(function(){var ins=document.querySelectorAll('input');var texts=[];"
      "function set(el,v){if(!v)return;el.value=v;"
      "el.dispatchEvent(new Event('input',{bubbles:true}));"
      "el.dispatchEvent(new Event('change',{bubbles:true}));}"
      "for(var i=0;i<ins.length;i++){var t=(ins[i].type||'').toLowerCase();"
      "var n=((ins[i].name||'')+' '+(ins[i].id||'')+' '+(ins[i].placeholder||'')).toLowerCase();"
      "if(t==='password'||n.indexOf('pass')>=0||n.indexOf('pwd')>=0){set(ins[i],${_js(pass)});}"
      "else if(t==='text'||t===''){texts.push(ins[i]);"
      "if(n.indexOf('user')>=0||n.indexOf('id')>=0){set(ins[i],${_js(uid)});}}}"
      "if(texts.length&&!texts[0].value){set(texts[0],${_js(uid)});}})();",
    );
  }

  String _js(String v) =>
      "'${v.replaceAll('\\', '\\\\').replaceAll("'", "\\'")}'";

  Future<void> _downloadPdf(String url) async {
    if (_downloading) return;
    setState(() => _downloading = true);
    try {
      final cookies =
          await WebViewCookieManager().getCookies(domain: Uri.parse(url));
      final res = await http.get(Uri.parse(url), headers: {
        if (cookies.isNotEmpty)
          'cookie': cookies.map((c) => '${c.name}=${c.value}').join('; '),
        'user-agent':
            'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/120 Mobile Safari/537.36',
      }).timeout(const Duration(seconds: 40));
      if (res.statusCode != 200 || res.bodyBytes.length < 100) {
        throw 'PDF নামানো যায়নি';
      }
      final dir = await getApplicationDocumentsDirectory();
      final file = File(
          '${dir.path}/admit_${DateTime.now().millisecondsSinceEpoch}.pdf');
      await file.writeAsBytes(res.bodyBytes, flush: true);
      if (mounted) setState(() => _pdfPath = file.path);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('অ্যাডমিট PDF নামানো যায়নি: $e')));
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _sharePdf() async {
    if (_pdfPath == null) return;
    await SharePlus.instance.share(ShareParams(
      files: [XFile(_pdfPath!)],
      text: 'অ্যাডমিট কার্ড — ${widget.org}, ${widget.post}',
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.appliedForm ? 'Applied Form' : 'অ্যাডমিট কার্ড'),
        actions: [
          if (_pdfPath != null)
            IconButton(
              icon: const Icon(Icons.share),
              tooltip: 'PDF শেয়ার করুন',
              onPressed: _sharePdf,
            ),
        ],
      ),
      body: Column(
        children: [
          Card(
            margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: ListTile(
              leading: const Icon(Icons.badge),
              title: Text('${widget.org} — ${widget.post}'),
              subtitle: Text([
                if (widget.userId != null) 'User ID: ${widget.userId}',
                if (widget.password != null) 'Password: ${widget.password}',
                widget.appliedForm
                    ? 'User ID/Password ঘরে বসানো হয়েছে, Submit চাপলেই আবেদনের কপি আসবে।'
                    : 'User ID/Password ঘরে বসানো হয়েছে, Submit চাপলেই অ্যাডমিট আসবে।',
              ].join('\n')),
            ),
          ),
          if (_downloading) const LinearProgressIndicator(),
          Expanded(
            child: _pdfPath != null
                ? PDFView(filePath: _pdfPath!)
                : WebViewWidget(controller: _web),
          ),
        ],
      ),
    );
  }
}
