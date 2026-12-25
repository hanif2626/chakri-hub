import 'dart:async';


import 'package:flutter/material.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../app_controller.dart';
import '../services/sms_payment_service.dart';
import '../services/webview_download.dart';
import '../widgets/admin_whatsapp_button.dart';
import 'payment_screen.dart';
import '../utils/open_external.dart';
import '../widgets/web_error_view.dart';

/// ট্র্যাকার থেকে এক চাপে অ্যাডমিট কার্ড / Applied Form পেজ — সেভ করা
/// User ID/Password দেখানো থাকে, PDF নামলে অ্যাপেই খোলে ও শেয়ার করা যায়।
/// ফি বাকি থাকলে এই পেজেই পেমেন্টের অপশন আসে (Applied Form দেখতে
/// পেমেন্ট নিশ্চিত করা লাগে না — পেজটা সবসময় খুলবে)।
class AdmitScreen extends StatefulWidget {
  final String org;
  final String post;
  final String applyUrl;
  final String? userId;
  final String? password;

  /// true হলে অ্যাডমিটের বদলে Applied Form (Applicant's Copy) পেজ।
  final bool appliedForm;

  /// পেমেন্ট অবস্থা — ফি বাকি থাকলে পেমেন্ট কার্ড দেখানোর জন্য।
  final AppController? controller;
  final String? designationId;
  final bool manual;
  final bool? paid;
  final String? keyword;
  final String? feeDeadline;
  const AdmitScreen({
    super.key,
    required this.org,
    required this.post,
    required this.applyUrl,
    this.userId,
    this.password,
    this.appliedForm = false,
    this.controller,
    this.designationId,
    this.manual = false,
    this.paid,
    this.keyword,
    this.feeDeadline,
  });

  @override
  State<AdmitScreen> createState() => _AdmitScreenState();
}

class _AdmitScreenState extends State<AdmitScreen> {
  late final WebViewController _web;
  String? _pdfPath;
  bool _downloading = false;
  bool _resolving = true;
  bool _notFound = false;

  // SMS ফি পেমেন্ট অবস্থা (ফি বাকি থাকলেই কার্ড আসে)
  bool _paid = false;
  String? _password;
  String _payStage = ''; // '' | waitingPin | confirm | waitingDone | paid
  String? _payAmount;
  bool _hasOwnSim = false;

  /// পেমেন্ট কার্ড ডিফল্টে গোটানো (এক লাইনের বার) — পুরো কার্ড
  /// খোলা থাকলে তথ্য কার্ডসহ উপরের অংশই স্ক্রিনের অর্ধেকের বেশি
  /// খেয়ে ফেলত, WebView-র পেজটা নিচে চাপা পড়ে Submit ঘর
  /// দেখাই যেত না (Column-এর উপরের অংশ scroll হয় না)।
  /// "ফি দিন" চাপলে খুলবে; SMS ধাপ শুরু হলে নিজে থেকে খোলা থাকবে।
  bool _payExpanded = false;
  Timer? _payTimer;
  String? _webError;
  String _currentUrl = '';
  Timer? _loadTimer;
  final _pinController = TextEditingController();

  String get _keyword {
    final saved = (widget.keyword ?? '').trim();
    return saved.isNotEmpty ? saved : orgCodeFromUrl(widget.applyUrl);
  }

  bool get _showPaymentCard =>
      widget.appliedForm &&
      !_paid &&
      (widget.userId ?? '').trim().isNotEmpty;

  /// Teletalk-এ Applicant's Copy-র ঠিকানা প্রতিষ্ঠানভেদে আলাদা:
  /// কোথাও `applicantcopy.php` (যেমন sbc.teletalk.com.bd/sbc2026/),
  /// কোথাও `options/plog.php`। applyUrl অনেক সময় শুধু root
  /// (https://sbc.teletalk.com.bd/) — আসল সার্কুলার সাব-ফোল্ডারে
  /// (sbc2026/) থাকে, তাই হোমপেজের লিংক ধরে সাব-ফোল্ডার পর্যন্ত
  /// খুঁজতে হয়। আন্দাজের ঠিকানা যাচাই ছাড়া কখনো খোলা হয় না —
  /// আগের বাগে যাচাই ব্যর্থ হলেও প্রথম আন্দাজটাই খুলে 404 দেখাত।
  String get _basePath {
    final uri = Uri.tryParse(widget.applyUrl);
    if (uri == null) return '';
    final segs = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segs.isNotEmpty && segs.last.contains('.')) segs.removeLast();
    // applyUrl-এ সরাসরি options/admitcard থাকলে সেটুকু বাদ।
    final cut = segs.indexWhere((s) =>
        s == 'options' ||
        s == 'admitcard' ||
        s == 'appcopy' ||
        s == 'applicantcopy.php');
    final keep = cut >= 0 ? segs.sublist(0, cut) : segs;
    return keep.isEmpty ? '' : '/${keep.join('/')}';
  }

  /// applyUrl-এর আসল scheme আগে, তারপর অন্য scheme — কোনো সাইট
  /// শুধু http-তে, কোনোটা শুধু https-এ ঠিকমতো সাড়া দেয়।
  List<String> get _schemes {
    final scheme = Uri.tryParse(widget.applyUrl)?.scheme ?? '';
    final first = scheme == 'http' ? 'http' : 'https';
    return [first, first == 'https' ? 'http' : 'https'];
  }

  String get _host => Uri.tryParse(widget.applyUrl)?.host ?? '';

  List<String> get _candidates {
    if (_host.isEmpty) return const [];
    final paths = widget.appliedForm
        ? [
            '$_basePath/applicantcopy.php',
            '$_basePath/options/plog.php',
            '$_basePath/appcopy/',
            '/applicantcopy.php',
            '/options/plog.php',
            '$_basePath/options/',
          ]
        : [
            '$_basePath/admitcard/',
            '$_basePath/admitcard/index.php',
            '/admitcard/',
            '/admitcard/index.php',
          ];
    return [
      for (final scheme in _schemes)
        for (final p in paths) '$scheme://$_host$p',
    ].toSet().toList();
  }

  List<String> get _homes {
    if (_host.isEmpty) return const [];
    return [
      for (final scheme in _schemes) ...[
        '$scheme://$_host$_basePath/',
        '$scheme://$_host/',
      ],
    ].toSet().toList();
  }

  Future<String?> _fetchHtml(String url) async {
    try {
      final res = await http.get(Uri.parse(url), headers: {
        'user-agent':
            'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/120 Mobile Safari/537.36',
      }).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;
      if (res.body.toLowerCase().contains('404 not found')) return null;
      return res.body;
    } catch (_) {
      return null;
    }
  }

  /// HTML-এর সব লিংক (href, লেখা) — একই host-এরগুলোই শুধু।
  List<({String url, String text})> _anchors(String html, String pageUrl) {
    final out = <({String url, String text})>[];
    final anchor = RegExp(
      r'''<a[^>]+href\s*=\s*["']([^"']+)["'][^>]*>(.*?)</a>''',
      caseSensitive: false,
      dotAll: true,
    );
    for (final m in anchor.allMatches(html)) {
      final href = (m.group(1) ?? '').trim();
      if (href.isEmpty ||
          href.startsWith('#') ||
          href.startsWith('javascript') ||
          href.startsWith('mailto')) {
        continue;
      }
      final resolved = Uri.parse(pageUrl).resolve(href);
      if (resolved.host != _host) continue;
      final text = (m.group(2) ?? '')
          .replaceAll(RegExp(r'<[^>]*>'), ' ')
          .toLowerCase();
      out.add((url: resolved.toString(), text: text));
    }
    return out;
  }

  bool _isTargetLink(String url, String text) {
    final lower = url.toLowerCase();
    return widget.appliedForm
        ? (text.contains('applicant') ||
            lower.contains('applicantcopy') ||
            lower.contains('plog') ||
            lower.contains('appcopy'))
        : (text.contains('admit') || lower.contains('admitcard'));
  }

  /// হোমপেজ থেকে আসল লিংক খোঁজে। হোমপেজে সরাসরি না থাকলে
  /// সার্কুলারের সাব-ফোল্ডারগুলোতে (যেমন sbc2026/) ঢুকে খোঁজে —
  /// applyUrl শুধু root হলে আসল পেজ ওই সাব-ফোল্ডারেই থাকে।
  Future<String?> _linkFromHome() async {
    final hostLabel = _host.split('.').first.toLowerCase();
    final year = DateTime.now().year;
    for (final home in _homes) {
      final html = await _fetchHtml(home);
      if (html == null) continue;
      final links = _anchors(html, home);
      for (final link in links) {
        if (_isTargetLink(link.url, link.text)) return link.url;
      }
      // সার্কুলার সাব-ফোল্ডার: এক ধাপের ফোল্ডার, নামে সাধারণত
      // প্রতিষ্ঠানের কোড + সাল থাকে (sbc2026, msw2024…)।
      final folders = <({String url, int score, int order})>[];
      for (var i = 0; i < links.length; i++) {
        final uri = Uri.tryParse(links[i].url);
        if (uri == null) continue;
        final segs = uri.pathSegments.where((s) => s.isNotEmpty).toList();
        if (segs.length != 1 || segs.first.contains('.')) continue;
        final name = segs.first.toLowerCase();
        var score = 0;
        if (name.startsWith(hostLabel)) score += 10;
        if (name.contains('$year')) score += 5;
        if (name.contains('${year - 1}')) score += 2;
        if (links[i].text.contains('circular')) score += 1;
        folders.add((url: links[i].url, score: score, order: i));
      }
      folders.sort((a, b) => b.score != a.score
          ? b.score.compareTo(a.score)
          : a.order.compareTo(b.order));
      for (final folder in folders.take(6)) {
        final folderHtml = await _fetchHtml(folder.url);
        if (folderHtml == null) continue;
        for (final link in _anchors(folderHtml, folder.url)) {
          if (_isTargetLink(link.url, link.text)) return link.url;
        }
      }
    }
    return null;
  }

  /// যাচাইয়ে পাস করা ঠিকানাই শুধু ফেরত দেয়; একটাও না মিললে null —
  /// তখন আন্দাজের 404 পেজ না খুলে অফিসিয়াল হোমপেজ + বাংলায়
  /// বার্তা ও আবার চেষ্টার বাটন দেখানো হয়।
  Future<String?> _resolveUrl() async {
    final fromHome = await _linkFromHome();
    if (fromHome != null) {
      final html = await _fetchHtml(fromHome);
      if (html != null) return fromHome;
    }
    for (final url in _candidates) {
      final html = await _fetchHtml(url);
      if (html == null) continue;
      final body = html.toLowerCase();
      if (body.contains('user id') ||
          body.contains('password') ||
          body.contains('applicant') ||
          body.contains('admit')) {
        return url;
      }
    }
    return null;
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _resolving = true;
        _notFound = false;
      });
    }
    final url = await _resolveUrl();
    if (!mounted) return;
    setState(() {
      _resolving = false;
      _notFound = url == null;
    });
    final target = url ??
        (_homes.isNotEmpty ? _homes.first : widget.applyUrl);
    if (target.isNotEmpty) _web.loadRequest(Uri.parse(target));
  }

  @override
  void initState() {
    super.initState();
    _paid = widget.paid == true;
    _password = widget.password;
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) {
        setState(() => _hasOwnSim = prefs.getBool('has_teletalk_sim') ?? false);
      }
    });
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        'DownloadFile',
        onMessageReceived: (message) {
          final parsed = WebViewDownload.parseMessage(message.message);
          if (parsed == null) return;
          _downloadPdf(parsed.url,
              method: parsed.method,
              fields: parsed.fields,
              pageUrl: parsed.page);
        },
      )
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (u) {
          if (mounted) {
            setState(() { _currentUrl = u; _webError = null; });
          }
          _loadTimer?.cancel();
          _loadTimer = Timer(const Duration(seconds: 30), () {
            if (mounted && _webError == null) {
              setState(() => _webError = webErrorReason(null));
            }
          });
        },
        onWebResourceError: (error) {
          if (error.isForMainFrame != true) return;
          _loadTimer?.cancel();
          if (mounted) setState(() => _webError = webErrorReason(error));
        },
        onPageFinished: (_) async {
          _loadTimer?.cancel();
          _web.runJavaScript(WebViewDownload.hookJs);
          _autofill();
          try {
            final blank = await _web.runJavaScriptReturningResult(
              "(function(){var t=document.body?document.body.innerText.trim():'';"
              "var n=document.body?document.body.children.length:0;"
              "return t.length<5 && n<3;})()",
            );
            if (blank.toString() == 'true' && mounted) {
              setState(() => _webError =
                  'সাইট থেকে ফাঁকা পেজ এসেছে — সাইট বন্ধ থাকতে '
                  'পারে, অথবা এখন সাড়া দিচ্ছে না।');
            }
          } catch (_) {}
        },
        onNavigationRequest: (request) {
          if (WebViewDownload.isDownloadUrl(request.url)) {
            _downloadPdf(request.url);
            return NavigationDecision.prevent;
          }
          return NavigationDecision.navigate;
        },
      ));
    _load();
  }

  @override
  void dispose() {
    _payTimer?.cancel();
    _loadTimer?.cancel();
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _autofill() async {
    final uid = widget.userId ?? '';
    final pass = _password ?? '';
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

  Future<void> _downloadPdf(
    String url, {
    String method = 'get',
    Map<String, String> fields = const {},
    String pageUrl = '',
  }) async {
    if (_downloading) return;
    setState(() => _downloading = true);
    try {
      final uid = widget.userId ?? '';
      final file = await WebViewDownload.fetchPdf(
        url: url,
        method: method,
        fields: fields,
        pageUrl: pageUrl,
        fileBaseName: widget.appliedForm
            ? (uid.isNotEmpty ? 'applicant_copy_$uid' : 'applicant_copy')
            : 'admit_${DateTime.now().millisecondsSinceEpoch}',
      );
      if (mounted) {
        setState(() => _pdfPath = file.path);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PDF ডাউনলোড হয়েছে ✓')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('PDF নামানো যায়নি: $e')));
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

  // ---- ফি পেমেন্ট (আবেদনের ফর্ম স্ক্রিনের একই SMS ধাপ) ----

  Future<void> _sendSmsOrOpen(String body) => openExternal(
        context,
        'sms:16222?body=${Uri.encodeComponent(body)}',
        external: false,
        failMessage: 'SMS অ্যাপ খোলা যায়নি। নিজে 16222 নম্বরে SMS পাঠান।',
      );

  void _startPayPolling() {
    _payTimer?.cancel();
    _payTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      for (final body in await SmsPaymentService.drainBodies()) {
        final pin = SmsPaymentService.parsePinSms(body);
        if (pin != null && _payStage == 'waitingPin' && mounted) {
          setState(() {
            _payAmount = pin.amount;
            _pinController.text = pin.pin;
            _payStage = 'confirm';
            _payExpanded = true;
          });
        }
        final ok = SmsPaymentService.parseSuccessSms(body);
        if (ok != null && mounted) {
          _payTimer?.cancel();
          setState(() {
            _password = ok.password;
            _paid = true;
            _payStage = 'paid';
          });
          final controller = widget.controller;
          final id = widget.designationId;
          if (controller != null && id != null && id.isNotEmpty) {
            if (widget.manual) {
              await controller.updateManualApplication(id, {
                'userId': ok.userId,
                'password': ok.password,
                'paid': true,
              });
            } else {
              await controller.savePayment(id, {
                ...?controller.paymentOf(id),
                'userId': ok.userId,
                'password': ok.password,
                'keyword': _keyword,
                'feeDeadline': widget.feeDeadline,
                'paid': true,
                'org': widget.org,
                'post': widget.post,
                'applyUrl': widget.applyUrl,
              });
            }
          }
          _autofill();
        }
      }
    });
  }

  Future<void> _payStep1() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('pending_fee_keyword', _keyword);
    if (widget.designationId != null) {
      await prefs.setString(
          'pending_fee_designation', widget.designationId!);
    }
    await SmsPaymentService.drainBodies();
    setState(() {
      _payStage = 'waitingPin';
      _payExpanded = true;
    });
    _startPayPolling();
    await _sendSmsOrOpen('$_keyword ${widget.userId}');
  }

  Future<void> _payStep2() async {
    final pin = _pinController.text.trim();
    if (pin.isEmpty) return;
    setState(() => _payStage = 'waitingDone');
    _startPayPolling();
    await _sendSmsOrOpen('$_keyword YES $pin');
  }

  Widget _paymentCard(ThemeData theme) {
    // গোটানো অবস্থা: এক লাইনের বার — পেজটা পুরো দেখা যাবে,
    // ফি দিতে চাইলে "ফি দিন" চাপলেই কার্ড খুলবে।
    if (!_payExpanded && _payStage == '') {
      return Card(
        margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        child: InkWell(
          onTap: () => setState(() => _payExpanded = true),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
            child: Row(
              children: [
                const Icon(Icons.warning_amber_rounded,
                    color: Colors.orange, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'ফি এখনো বাকি'
                    '${widget.feeDeadline != null ? ' — শেষ সময়: ${widget.feeDeadline}' : ''}',
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                FilledButton(
                  onPressed: () => setState(() => _payExpanded = true),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  child: const Text('ফি দিন'),
                ),
                const Icon(Icons.expand_more),
              ],
            ),
          ),
        ),
      );
    }
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => setState(() => _payExpanded = false),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'ফি এখনো বাকি — এখান থেকেই দিন',
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                  const Icon(Icons.expand_less),
                ],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '${widget.feeDeadline != null ? 'শেষ সময়: ${widget.feeDeadline}। ' : ''}'
              'সময় পেরিয়ে গেলে আবেদন বাতিল হয়ে যাবে।',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            if (_payStage == '')
              FilledButton.icon(
                onPressed: _keyword.isEmpty ? null : _payStep1,
                icon: const Icon(Icons.sms),
                label: const Text('SMS দিয়ে ফি দিন (16222)'),
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(44)),
              )
            else if (_payStage == 'waitingPin')
              const Row(
                children: [
                  SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2)),
                  SizedBox(width: 10),
                  Expanded(
                      child: Text(
                          'Messages-এই থাকুন। ফিরতি SMS-এর নির্দেশ অনুযায়ী ওই থ্রেডেই উত্তর পাঠান। অ্যাপে ফিরে আসতে হবে না।')),
                ],
              )
            else if (_payStage == 'confirm') ...[
              Text(
                'ফিরতি SMS এসেছে। ${_payAmount != null ? 'টাকা কাটবে: ৳$_payAmount। ' : ''}নিশ্চিত করে দ্বিতীয় SMS পাঠান।',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _payStep2,
                icon: const Icon(Icons.check),
                label: Text(
                    'নিশ্চিত করুন${_payAmount != null ? ' — ৳$_payAmount কাটবে' : ''}'),
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(44)),
              ),
            ] else if (_payStage == 'waitingDone')
              const Row(
                children: [
                  SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2)),
                  SizedBox(width: 10),
                  Expanded(
                      child: Text(
                          'দ্বিতীয় SMS পাঠানো হয়েছে। ফিরতি SMS এলে User ID ও Password ট্র্যাকারে বসে যাবে।')),
                ],
              ),
            CheckboxListTile(
              dense: true,
              visualDensity: VisualDensity.compact,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _hasOwnSim,
              onChanged: (v) async {
                setState(() => _hasOwnSim = v ?? false);
                final prefs = await SharedPreferences.getInstance();
                await prefs.setBool('has_teletalk_sim', _hasOwnSim);
              },
              title: const Text('আমার নিজস্ব টেলিটক SIM আছে'),
              subtitle: _hasOwnSim
                  ? const Text('✓ নিজের SIM দিয়েই SMS-এ ফি দিন')
                  : null,
            ),
            if (!_hasOwnSim) ...[
              const SizedBox(height: 4),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => PaymentScreen(
                      orgName: widget.org,
                      postTitle: widget.post,
                      applyUrl: widget.applyUrl,
                      userId: widget.userId,
                      keyword: _keyword,
                    ),
                  ),
                ),
                icon: const Icon(Icons.qr_code_2),
                label: const Text('টেলিটক সিম নেই? এখানে পেমেন্ট করুন'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                  textStyle: const TextStyle(
                      fontSize: 15.5, fontWeight: FontWeight.bold),
                ),
              ),
              // SMS পেমেন্টের জায়গায় WhatsApp option আসবে না —
              // ফি-সহযোগিতার WhatsApp শুধু পেমেন্ট স্ক্রিনে থাকবে।
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasUserId = (widget.userId ?? '').trim().isNotEmpty;
    final hasPassword = (_password ?? '').trim().isNotEmpty;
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
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: ListTile(
              dense: true,
              visualDensity: VisualDensity.compact,
              leading: const Icon(Icons.badge),
              title: Text('${widget.org} — ${widget.post}'),
              subtitle: Text([
                if (hasUserId) 'User ID: ${widget.userId}',
                if (hasPassword) 'Password: $_password',
                if (_paid && hasPassword)
                  widget.appliedForm
                      ? 'User ID/Password ঘরে বসানো হয়েছে, Submit চাপলেই আবেদনের কপি আসবে।'
                      : 'User ID/Password ঘরে বসানো হয়েছে, Submit চাপলেই অ্যাডমিট আসবে।'
                else if (!_paid && widget.appliedForm)
                  'ফি এখনো বাকি, তবে Applied Form দেখতে পেমেন্ট লাগে না। '
                      'User ID ঘরে বসানো হয়েছে।'
                else if (hasUserId)
                  'User ID ঘরে বসানো হয়েছে।',
              ].join('\n')),
            ),
          ),
          if (_showPaymentCard) _paymentCard(theme),
          if (_payStage == 'paid')
            const Card(
              margin: EdgeInsets.fromLTRB(12, 4, 12, 4),
              child: ListTile(
                leading: Icon(Icons.check_circle, color: Colors.green),
                title: Text('ফি দেওয়া হয়েছে ✓'),
                subtitle:
                    Text('Password ট্র্যাকারে সেভ হয়েছে, ঘরেও বসানো হয়েছে।'),
              ),
            ),
          if (_notFound)
            Card(
              margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
              child: ListTile(
                leading: const Icon(Icons.error_outline),
                title: Text(widget.appliedForm
                    ? 'Applied Form-এর পেজটা খুঁজে পাওয়া যায়নি'
                    : 'অ্যাডমিট কার্ডের পেজটা খুঁজে পাওয়া যায়নি'),
                subtitle: const Text(
                    'প্রতিষ্ঠানের অফিসিয়াল হোমপেজ দেখানো হচ্ছে — সেখান '
                    'থেকে লিংকে চাপ দিন, অথবা আবার চেষ্টা করুন।'),
                trailing: TextButton(
                  onPressed: _load,
                  child: const Text('আবার চেষ্টা'),
                ),
              ),
            ),
          if (_downloading || _resolving) const LinearProgressIndicator(),
          Expanded(
            child: _pdfPath != null
                ? PDFView(filePath: _pdfPath!)
                : _webError != null
                    ? WebErrorView(
                        reason: _webError!,
                        url: _currentUrl.isEmpty
                            ? widget.applyUrl
                            : _currentUrl,
                        onRetry: () {
                          setState(() => _webError = null);
                          _web.reload();
                        },
                      )
                    : WebViewWidget(controller: _web),
          ),
        ],
      ),
    );
  }
}
