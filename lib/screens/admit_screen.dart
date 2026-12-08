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

  String get _admitUrl {
    final uri = Uri.tryParse(widget.applyUrl);
    if (uri == null || uri.host.isEmpty) return widget.applyUrl;
    return widget.appliedForm
        ? 'https://${uri.host}/appcopy/'
        : 'https://${uri.host}/admitcard/';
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
      ))
      ..loadRequest(Uri.parse(_admitUrl));
  }

  Future<void> _autofill() async {
    final uid = widget.userId ?? '';
    final pass = widget.password ?? '';
    if (uid.isEmpty && pass.isEmpty) return;
    await _web.runJavaScript(
      "(function(){var ins=document.querySelectorAll('input');"
      "for(var i=0;i<ins.length;i++){var t=(ins[i].type||'').toLowerCase();"
      "var n=((ins[i].name||'')+' '+(ins[i].id||'')).toLowerCase();"
      "if(t==='password'){ins[i].value=${_js(pass)};}"
      "else if(t==='text'&&(n.indexOf('user')>=0||n.indexOf('id')>=0)){ins[i].value=${_js(uid)};}"
      "ins[i].dispatchEvent(new Event('input',{bubbles:true}));"
      "ins[i].dispatchEvent(new Event('change',{bubbles:true}));}})();",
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
