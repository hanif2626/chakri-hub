import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../app_controller.dart';
import '../models/models.dart';
import '../services/filler_script.dart';
import '../services/sms_payment_service.dart';
import '../services/webview_download.dart';
import 'payment_screen.dart';
import '../utils/open_external.dart';
import '../widgets/web_error_view.dart';

/// Chrome-এর মতো full-screen ইন-অ্যাপ ব্রাউজার + ধাপে ধাপে ফর্ম ফিলার।
/// Submit ব্যবহারকারী নিজে করেন; CAPTCHA-তে হাত দেওয়া হয় না।
class ApplyFillerScreen extends StatefulWidget {
  final AppController controller;
  final Circular circular;
  final Designation designation;
  final String url;

  /// সার্কুলার কার্ড থেকে এলে পদ নিজে বাছা হবে না — posts.php-তে
  /// ব্যবহারকারী নিজে পদ বেছে Next দেবেন। পদের কার্ড থেকে এলে
  /// ওই পদ নিজে থেকে বেছে দেওয়া হবে (নিশ্চিত মিল পেলে)।
  final bool autoSelectPost;
  const ApplyFillerScreen({
    super.key,
    required this.controller,
    required this.circular,
    required this.designation,
    required this.url,
    this.autoSelectPost = true,
  });

  /// প্রতিষ্ঠানের সাইটের শুরুর পেজের ঠিকানা। সরাসরি posts.php-তে
  /// গেলে session থাকে না বলে পদের তালিকা ফাঁকা আসে (v72-এর বাগ) —
  /// তাই হোম পেজ থেকে Application Form লিংক দিয়ে ঢুকতে হয়,
  /// সেটা _autoAdvance নিজে করে দেয়।
  static String postsUrl(Circular circular, [Designation? d]) {
    final src = (d ?? (circular.designations.isNotEmpty
            ? circular.designations.first
            : null))
        ?.applyUrl
        .trim();
    final uri = src == null ? null : Uri.tryParse(src);
    if (uri != null && uri.host.isNotEmpty) {
      return '${uri.scheme}://${uri.host}/';
    }
    return d?.detailsUrl ?? '';
  }

  @override
  State<ApplyFillerScreen> createState() => _ApplyFillerScreenState();
}

class _ApplyFillerScreenState extends State<ApplyFillerScreen> {
  late final WebViewController _web;
  String _urlText = '';
  int _loadProgress = 0;
  String? _webError;
  Timer? _loadTimer;
  bool _filling = false;
  bool _done = false;
  bool _formReady = false;
  bool _isPreview = false;
  bool _downloadingCopy = false;
  String? _copyPdfPath;
  bool _barHidden = false;

  // ফর্ম পূরণে কোন প্রোফাইল যাবে: শুরুতে ডিফল্ট প্রোফাইলই থাকে,
  // expand বাটনে বাকি প্রোফাইলগুলো দেখিয়ে এখান থেকে বাছা যাবে।
  // এখানে বাছলে শুধু এই ফর্মের পূরণ বদলায়, অ্যাপের ডিফল্ট
  // প্রোফাইল বদলায় না।
  String? _selectedProfileId;
  bool _profilesExpanded = false;

  List<ApplicantProfile> get _profiles => widget.controller.profiles.isNotEmpty
      ? widget.controller.profiles
      : [widget.controller.defaultProfile];

  ApplicantProfile get _selectedProfile {
    for (final p in _profiles) {
      if (p.id == _selectedProfileId) return p;
    }
    return widget.controller.defaultProfile;
  }

  int _filled = 0;
  int _total = 0;
  List<String> _unresolved = [];

  // Teletalk ধাপ অটো-এগিয়ে নেওয়া: পদ tick + premium-এ No।
  // মিল না পেলে হাতে বাছার সুযোগই থাকে; বারবার চেষ্টা আটকাতে সীমা আছে।
  int _autoPostAttempts = 0;
  Designation? _resolvedDesignation;
  Designation get _designation => _resolvedDesignation ?? widget.designation;
  int _autoPremiumAttempts = 0;
  int _autoFormLinkAttempts = 0;
  bool _rootRetried = false;
  String? _autoNote;

  // SMS ফি পেমেন্ট অবস্থা
  String? _payUserId;
  bool _closedNotice = false;
  String _payKeyword = '';
  String? _payDeadline;
  String _payStage = ''; // '' | waitingPin | confirm | waitingDone | paid
  String? _payPin;
  String? _payAmount;
  String? _payPassword;
  bool _hasOwnSim = false;
  Timer? _payTimer;
  final _pinController = TextEditingController();

  int get _percent => _total == 0 ? 0 : ((_filled / _total) * 100).round();

  @override
  void initState() {
    super.initState();
    _urlText = widget.url;
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) {
        setState(() => _hasOwnSim = prefs.getBool('has_teletalk_sim') ?? false);
      }
    });
    // Back করে বেরিয়ে আবার ঢুকলেও SMS পেমেন্ট option হারাবে না:
    // এই সার্কুলারের কোনো পদের ফি বাকি থাকলে সেভ করা User ID/
    // keyword থেকে পেমেন্ট কার্ড আবার দেখাই। ফি দেওয়া হয়ে গেলে নয়।
    for (final d in widget.circular.designations) {
      final rec = widget.controller.paymentOf(d.id);
      final uid = rec?['userId']?.toString() ?? '';
      if (uid.isNotEmpty && rec?['paid'] != true) {
        _resolvedDesignation = d;
        _payUserId = uid;
        _payKeyword = rec?['keyword']?.toString() ?? '';
        _payDeadline = rec?['feeDeadline']?.toString();
        break;
      }
    }
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        'FillerProgress',
        onMessageReceived: _onProgress,
      )
      ..addJavaScriptChannel(
        'FilePick',
        onMessageReceived: _onFilePick,
      )
      ..addJavaScriptChannel(
        'DownloadFile',
        onMessageReceived: _onDownloadFile,
      )
      ..addJavaScriptChannel(
        'FieldFocus',
        onMessageReceived: (m) {
          // ৯৭–৯৯% পূরণের পর field-এ click করলে বার লুকিয়ে জায়গা
          // ছেড়ে দিই (বাকি ঘর হাতে পূরণ/Submit-এর জন্য)।
          // তার আগে বার থাকে, যাতে পূরণের অগ্রগতি দেখা যায়।
          if (mounted && !_barHidden && _percent >= 97) {
            setState(() => _barHidden = true);
          }
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (mounted) setState(() => _loadProgress = p);
          },
          onPageStarted: (u) {
            if (mounted) {
              setState(() {
                _urlText = u;
                _formReady = false;
                _webError = null;
              });
            }
            _loadTimer?.cancel();
            _loadTimer = Timer(const Duration(seconds: 30), () {
              if (mounted && _loadProgress < 100 && _webError == null) {
                setState(() => _webError = webErrorReason(null));
              }
            });
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame != true) return;
            _loadTimer?.cancel();
            if (mounted) {
              setState(() => _webError = webErrorReason(error));
            }
          },
          onPageFinished: (u) async {
            _loadTimer?.cancel();
            if (mounted) setState(() => _urlText = u);
            // ফাঁকা/কালো পেজ: লোড শেষ কিন্তু কিছুই নেই।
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
            _web.runJavaScript(
              "(function(){var sw2=window.screen.width||window.innerWidth;var kids=document.body?document.body.children:[];var minL=1e9,maxR=0;for(var i=0;i<kids.length;i++){var r=kids[i].getBoundingClientRect();if(r.width>0){if(r.left<minL)minL=r.left;if(r.right>maxR)maxR=r.right;}}var cw=maxR-minL;if(cw<50)cw=Math.max(document.documentElement.scrollWidth||0,document.body?document.body.scrollWidth:0);if(cw>50){var m=document.querySelector('meta[name=viewport]');if(!m){m=document.createElement('meta');m.name='viewport';document.head.appendChild(m);}m.content='width='+Math.round(cw)+', initial-scale='+(sw2/cw)+', maximum-scale=3, user-scalable=yes';if(document.body)document.body.style.margin='0';}})();",
            );
            _web.runJavaScript(
              "(function(){if(window.__jhFocusHook)return;window.__jhFocusHook=1;document.addEventListener('focusin',function(e){var t=e.target;if(!t||!t.tagName)return;var tag=t.tagName.toLowerCase();if(tag==='input'||tag==='select'||tag==='textarea'){try{FieldFocus.postMessage('focus');}catch(_){}var n=((t.name||'')+' '+(t.id||'')+' '+(t.placeholder||'')).toLowerCase();if(n.indexOf('captcha')>=0||n.indexOf('security')>=0){setTimeout(function(){t.scrollIntoView({block:'center'});},350);}}},true);})();",
            );
            _web.runJavaScript(WebViewDownload.hookJs);
            _web.runJavaScript(
              "(function(){if(window.__jhFileHook)return;window.__jhFileHook=1;document.addEventListener('click',function(e){var t=e.target;if(t&&t.tagName==='INPUT'&&(t.type||'').toLowerCase()==='file'){e.preventDefault();e.stopPropagation();window.__jhFileInput=t;FilePick.postMessage(JSON.stringify({name:t.name||'',id:t.id||''}));}},true);})();",
            );
            try {
              final r = await _web.runJavaScriptReturningResult(
                "(function(){var n=document.querySelectorAll('input,select,textarea').length;var t=(document.body?document.body.innerText:'').toLowerCase();return n>=10 && (t.indexOf('applicant')>=0 || t.indexOf('application form')>=0);})()",
              );
              final ready = r.toString() == 'true';
              if (mounted) {
                setState(() => _formReady = ready);
              }
              if (!ready) await _autoAdvance();
            } catch (_) {}
            // Applicant's Copy পেজ হলে User ID ও SMS তথ্য পড়ে নিই।
            try {
              final t = await _web.runJavaScriptReturningResult(
                "(function(){return document.body?document.body.innerText:'';})()",
              );
              var text = t.toString();
              if (text.startsWith('"')) {
                text = jsonDecode(text).toString();
              }
              if (mounted) {
                setState(() => _isPreview =
                    u.contains('preview') ||
                        u.contains('appcopy') ||
                        text.contains('Application Preview') ||
                        text.contains("APPLICANT'S COPY"));
                setState(() => _closedNotice =
                    text.contains('Previous Circulars') &&
                        !text.contains('Application Form'));
              }
              final parsed = SmsPaymentService.parseApplicantCopy(text);
              if (parsed != null && mounted && _payStage != 'paid') {
                // কোন পদে আবেদন হলো পেজের লেখা থেকে মিলিয়ে নিই,
                // যাতে ট্র্যাকারে ঠিক পদটাই বসে।
                for (final d in widget.circular.designations) {
                  if ((d.titleEn.isNotEmpty && text.contains(d.titleEn)) ||
                      (d.titleBn.isNotEmpty && text.contains(d.titleBn))) {
                    _resolvedDesignation = d;
                    break;
                  }
                }
                setState(() {
                  _payUserId = parsed.userId;
                  _payKeyword = parsed.keyword;
                  _payDeadline = parsed.deadline;
                });
                await widget.controller.savePayment(_designation.id, {
                  'userId': parsed.userId,
                  'keyword': parsed.keyword,
                  'feeDeadline': parsed.deadline,
                  'paid': false,
                  'org': widget.circular.org,
                  'post': _designation.title,
                  'applyUrl': _designation.applyUrl,
                });
                await widget.controller.setApplied(_designation.id, true);
              }
            } catch (_) {}
          },
          onNavigationRequest: (req) {
            final scheme = Uri.tryParse(req.url)?.scheme ?? '';
            if (scheme != 'http' && scheme != 'https') {
              return NavigationDecision.prevent;
            }
            // Download URL পেজ হিসেবে খুললে WebView আবার একই
            // download-এই ফিরে যায়, ফাইল নামে না — নিজে নামাই।
            if (WebViewDownload.isDownloadUrl(req.url)) {
              _downloadCopy(url: req.url, pageUrl: _urlText);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      );
    final platform = _web.platform;
    if (platform is AndroidWebViewController) {
      platform.setUseWideViewPort(true);
      platform.setOnShowFileSelector((params) async {
        final saved = _savedDocs();
        if (saved.isNotEmpty && mounted) {
          final chosen = await showDialog<String>(
            context: context,
            builder: (ctx) => SimpleDialog(
              title: const Text('কোন ফাইল দেবেন?'),
              children: [
                for (final d in saved)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(ctx, d.path),
                    child: Text('সেভ করা ${d.type}'),
                  ),
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, ''),
                  child: const Text('ফোন থেকে বাছুন'),
                ),
              ],
            ),
          );
          if (chosen != null && chosen.isNotEmpty) {
            try {
              final copy = File(
                  '${Directory.systemTemp.path}/upload_${DateTime.now().millisecondsSinceEpoch}.jpg');
              await File(chosen).copy(copy.path);
              return [copy.path];
            } catch (_) {
              return [chosen];
            }
          }
          if (chosen == null) return <String>[];
        }
        final result = await FilePicker.platform.pickFiles(
          allowMultiple: params.mode == FileSelectorMode.openMultiple,
          type: FileType.any,
        );
        final paths = result?.files
                .map((f) => f.path)
                .whereType<String>()
                .toList() ??
            <String>[];
        // WebView-তে ফাইলের নাম হারিয়ে গেলে টেলিটক .jpg চিনতে পারে না;
        // তাই স্পষ্ট .jpg নামে কপি করে সেই পথ ফেরত দিই।
        final fixed = <String>[];
        for (final path in paths) {
          try {
            final copy = File(
                '${Directory.systemTemp.path}/upload_${DateTime.now().millisecondsSinceEpoch}.jpg');
            await File(path).copy(copy.path);
            fixed.add(copy.path);
          } catch (_) {
            fixed.add(path);
          }
        }
        return fixed;
      });
    }
    final uri = Uri.tryParse(widget.url);
    if (uri != null) _web.loadRequest(uri);
  }

  /// Teletalk-এর শুরুর ধাপগুলো নিজে এগিয়ে নেয় যাতে আলাদা পদে Apply
  /// চাপার মানে থাকে: Application Form লিংক → posts.php-তে ওই পদ tick
  /// করে Next → premium প্রশ্নে No বেছে Next → সরাসরি আবেদন ফর্ম।
  /// পদ নামে নিশ্চিত মিল না পেলে কিছুই করে না, হাতে বাছা যাবে।
  Future<void> _autoAdvance() async {
    if (_autoPostAttempts >= 2 &&
        _autoPremiumAttempts >= 2 &&
        _autoFormLinkAttempts >= 1) {
      return;
    }
    final targets = jsonEncode(widget.autoSelectPost
        ? [
            widget.designation.titleEn,
            widget.designation.titleBn,
          ].where((s) => s.trim().isNotEmpty).toList()
        : <String>[]);
    final script = '''
(function(){
  var targets = $targets;
  function norm(s){return (s||'').toLowerCase().replace(/[^a-z0-9\\u0980-\\u09ff]+/g,' ').trim().replace(/\\s+/g,' ');}
  var bodyText = document.body ? document.body.innerText : '';
  var lower = bodyText.toLowerCase();
  if (lower.indexOf('applicant') >= 0 && document.querySelectorAll('input,select,textarea').length >= 10) return 'none';
  function clickNext(){
    var els = document.querySelectorAll('input[type=submit],input[type=button],button,a');
    for (var i=0;i<els.length;i++){
      var t = norm(els[i].value || els[i].innerText || '');
      if (t === 'next') { els[i].click(); return true; }
    }
    return false;
  }
  function labelOf(el){
    if (el.id) { var l = document.querySelector('label[for="' + el.id + '"]'); if (l) return l.innerText; }
    var p = el.closest ? el.closest('label') : null;
    if (p) return p.innerText;
    var n = el.nextSibling;
    var txt = '';
    while (n && txt.length < 120) { txt += (n.innerText || n.textContent || ''); if ((n.tagName||'')==='BR') break; n = n.nextSibling; }
    if (txt.trim()) return txt;
    return el.parentElement ? el.parentElement.innerText : '';
  }
  // premium ধাপ: প্রশ্নে premium থাকলে No বেছে Next।
  if (lower.indexOf('premium') >= 0) {
    var radios = document.querySelectorAll('input[type=radio]');
    for (var i=0;i<radios.length;i++){
      var lt = norm(labelOf(radios[i]));
      var v = norm(radios[i].value || '');
      if (lt === 'no' || v === 'no' || v === '0') {
        radios[i].checked = true;
        radios[i].dispatchEvent(new Event('change',{bubbles:true}));
        radios[i].click();
        return clickNext() ? 'premium' : 'premium-nonnext';
      }
    }
    return 'none';
  }
  // পদ বাছার ধাপ: checkbox-গুলোর label-এর সাথে পদের নাম মেলানো।
  var boxes = document.querySelectorAll('input[type=checkbox],input[type=radio]');
  if (boxes.length > 0 && targets.length > 0) {
    var nts = targets.map(norm).filter(function(s){return s.length >= 3;});
    var best = null, bestScore = 0, tie = false;
    for (var i=0;i<boxes.length;i++){
      var lab = norm(labelOf(boxes[i]));
      if (!lab) continue;
      var score = 0;
      for (var j=0;j<nts.length;j++){
        var t = nts[j];
        if (lab === t) score = Math.max(score, 100);
        else if (lab.indexOf(t) >= 0 || t.indexOf(lab) >= 0) score = Math.max(score, 80);
        else {
          var tw = t.split(' '), lw = lab.split(' '), hit = 0;
          for (var k=0;k<tw.length;k++) if (lw.indexOf(tw[k]) >= 0) hit++;
          if (tw.length) score = Math.max(score, Math.round(70 * hit / tw.length));
        }
      }
      if (score > bestScore) { bestScore = score; best = boxes[i]; tie = false; }
      else if (score === bestScore && score > 0) { tie = true; }
    }
    if (best && !tie && bestScore >= 70) {
      if (!best.checked) best.click();
      best.checked = true;
      best.dispatchEvent(new Event('change',{bubbles:true}));
      return clickNext() ? 'post' : 'post-nonnext';
    }
    // checkbox/radio আছে কিন্তু নিশ্চিত মিল নেই — হাতে বাছতে দাও।
    if (location.pathname.indexOf('posts') >= 0) return targets.length ? 'nomatch' : 'manual';
    return 'none';
  }
  // posts.php-তে এসেও পদের তালিকা না থাকলে (session ছাড়া সরাসরি
  // ঢুকলে এমন হয়) হোম পেজ থেকে আবার ঢুকতে হবে।
  if (location.pathname.indexOf('posts') >= 0 && boxes.length === 0) {
    return 'blankposts';
  }
  // পদ আছে কিন্তু নিজে বাছার কথা নয় — হাতে বাছতে বলো।
  if (boxes.length > 0 && targets.length === 0 &&
      location.pathname.indexOf('posts') >= 0) {
    return 'manual';
  }
  // শুরুর পেজ: Application Form লিংকে ঢোকা।
  var links = document.querySelectorAll('a,button,input[type=button],input[type=submit]');
  for (var i=0;i<links.length;i++){
    var t = norm(links[i].value || links[i].innerText || '');
    if (t.indexOf('application form') >= 0) { links[i].click(); return 'formlink'; }
  }
  return 'none';
})()
''';
    try {
      final r = await _web.runJavaScriptReturningResult(script);
      var action = r.toString().replaceAll('"', '');
      if (!mounted) return;
      setState(() {
        switch (action) {
          case 'post':
            _autoPostAttempts++;
            _autoNote =
                '“${widget.designation.title}” পদটা নিজে বেছে এগিয়ে নেওয়া হয়েছে।';
            break;
          case 'premium':
            _autoPremiumAttempts++;
            _autoNote = 'Premium প্রশ্নে No বেছে ফর্মে এগিয়ে নেওয়া হয়েছে।';
            break;
          case 'formlink':
            _autoFormLinkAttempts++;
            break;
          case 'blankposts':
            // তালিকা ফাঁকা — হোম পেজ থেকে একবার আবার ঢোকো।
            if (!_rootRetried) {
              _rootRetried = true;
              _autoFormLinkAttempts = 0;
              final uri = Uri.tryParse(_urlText);
              if (uri != null && uri.host.isNotEmpty) {
                _web.loadRequest(
                    Uri.parse('${uri.scheme}://${uri.host}/'));
              }
            }
            break;
          case 'manual':
            _autoPostAttempts = 2;
            _autoNote = 'পদ বেছে Next চাপুন — তারপর ফর্ম নিজে থেকে পূরণ হবে।';
            break;
          case 'nomatch':
            _autoPostAttempts = 2;
            _autoNote =
                'পদের নাম নিশ্চিতভাবে মেলেনি — তালিকা থেকে “${widget.designation.title}” নিজে tick করে Next চাপুন।';
            break;
          case 'post-nonnext':
            _autoPostAttempts = 2;
            _autoNote =
                '“${widget.designation.title}” tick করা হয়েছে — Next চাপুন।';
            break;
          case 'premium-nonnext':
            _autoPremiumAttempts = 2;
            _autoNote = 'Premium-এ No বাছা হয়েছে — Next চাপুন।';
            break;
        }
      });
    } catch (_) {}
  }

  /// আবেদনে বাছা প্রোফাইলের (না বাছলে ডিফল্টের) নিজের
  /// ছবি/স্বাক্ষরই যাবে — অন্য প্রোফাইলের ছবি ভুল করে যাবে না।
  /// পুরনো global ডকুমেন্ট (profileId খালি) শুধু ওই প্রোফাইলের
  /// ছবি সেভ না থাকলে।
  List<DocumentEntry> _savedDocs() {
    final profile = _selectedProfile;
    final out = <DocumentEntry>[];
    if (profile.photoPath.isNotEmpty) {
      out.add(DocumentEntry(
        id: 'profile-photo',
        type: 'ছবি (Photo)',
        name: profile.photoPath.split('/').last,
        path: profile.photoPath,
        profileId: profile.id,
      ));
    }
    if (profile.signaturePath.isNotEmpty) {
      out.add(DocumentEntry(
        id: 'profile-sign',
        type: 'স্বাক্ষর (Signature)',
        name: profile.signaturePath.split('/').last,
        path: profile.signaturePath,
        profileId: profile.id,
      ));
    }
    if (out.isNotEmpty) return out;
    final byType = <String, DocumentEntry>{};
    for (final d in widget.controller.documents) {
      if (d.path.isEmpty) continue;
      if (d.profileId.isNotEmpty && d.profileId != profile.id) continue;
      if (!d.type.contains('ছবি') && !d.type.contains('স্বাক্ষর')) continue;
      byType[d.type] = d;
    }
    return byType.values.toList();
  }

  Future<void> _onFilePick(JavaScriptMessage message) async {
    // WebView-র file chooser সাইটে ফাইলের নাম/ধরন ঠিকমতো পৌঁছে দেয় না,
    // তাই ছবি নিজে পড়ে সঠিক নাম ও image/jpeg ধরনসহ ইনপুটে বসাই।
    final saved = _savedDocs();
    String? path;
    if (saved.isNotEmpty && mounted) {
      final chosen = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('কোন ফাইল দেবেন?'),
          children: [
            for (final d in saved)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, d.path),
                child: Text('সেভ করা ${d.type}'),
              ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, ''),
              child: const Text('ফোন থেকে বাছুন'),
            ),
          ],
        ),
      );
      if (chosen == null) return;
      if (chosen.isNotEmpty) path = chosen;
    }
    if (path == null) {
      final result = await FilePicker.platform.pickFiles(type: FileType.any);
      path = result?.files.first.path;
      if (path == null) return;
    }
    try {
      final bytes = await File(path).readAsBytes();
      final b64 = base64Encode(bytes);
      await _web.runJavaScript(
        "(function(){var inp=window.__jhFileInput;if(!inp)return;"
        "var bin=atob('$b64');var arr=new Uint8Array(bin.length);"
        "for(var i=0;i<bin.length;i++)arr[i]=bin.charCodeAt(i);"
        "var f=new File([arr],'photo.jpg',{type:'image/jpeg'});"
        "var dt=new DataTransfer();dt.items.add(f);inp.files=dt.files;"
        "inp.dispatchEvent(new Event('input',{bubbles:true}));"
        "inp.dispatchEvent(new Event('change',{bubbles:true}));})();",
      );
    } catch (_) {}
  }

  /// পেজের Download বাটনের click JS hook ধরে এখানে পাঠায়।
  void _onDownloadFile(JavaScriptMessage message) {
    final parsed = WebViewDownload.parseMessage(message.message);
    if (parsed == null) return;
    _downloadCopy(
      url: parsed.url,
      method: parsed.method,
      fields: parsed.fields,
      pageUrl: parsed.page,
    );
  }

  /// Applicant's Copy PDF নামিয়ে share sheet খোলে — ওখান থেকে
  /// ফোনে সেভ, Drive-এ রাখা বা print করা যাবে। ব্যর্থ হলে
  /// কারণটা পর্দায় দেখায়, চুপচাপ নয়।
  Future<void> _downloadCopy({
    required String url,
    String method = 'get',
    Map<String, String> fields = const {},
    String pageUrl = '',
  }) async {
    if (_downloadingCopy) return;
    setState(() => _downloadingCopy = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Applicant's Copy ডাউনলোড হচ্ছে…")),
    );
    try {
      final uid = _payUserId ?? '';
      final file = await WebViewDownload.fetchPdf(
        url: url,
        method: method,
        fields: fields,
        pageUrl: pageUrl,
        fileBaseName:
            uid.isNotEmpty ? 'applicant_copy_$uid' : 'applicant_copy',
      );
      if (!mounted) return;
      setState(() => _copyPdfPath = file.path);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text("Applicant's Copy ডাউনলোড হয়েছে ✓")),
      );
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path)],
        text: "Applicant's Copy — ${widget.circular.org}, ${_designation.title}",
      ));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("ডাউনলোড হয়নি: $e")),
        );
      }
    } finally {
      if (mounted) setState(() => _downloadingCopy = false);
    }
  }

  /// অ্যাপের নিজের বাটন থেকে পেজের Download বাটনটাই চাপি —
  /// hook ধরে PDF নামিয়ে দেবে। বাটন না থাকলে সেটাই জানাই।
  Future<void> _tapPageDownload() async {
    if (_downloadingCopy) return;
    try {
      final r =
          await _web.runJavaScriptReturningResult(WebViewDownload.clickDownloadJs);
      if (r.toString().replaceAll('"', '') != 'clicked' && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text(
                  'এই পেজে Download বাটন পাওয়া যায়নি — পেজটা reload করে দেখুন')),
        );
      }
    } catch (_) {}
  }

  void _onProgress(JavaScriptMessage message) {
    try {
      final j = jsonDecode(message.message) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _filled = (j['filled'] as num?)?.toInt() ?? _filled;
        _total = (j['total'] as num?)?.toInt() ?? _total;
        _done = j['done'] as bool? ?? false;
        _unresolved = ((j['unresolved'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList();
        if (_done) _filling = false;
        // ফর্ম ১০০% পূরণ হলে বার নিজে লুকিয়ে যাবে।
        if (_percent >= 100) _barHidden = true;
      });
    } catch (_) {
      // ভুল বার্তা উপেক্ষা — ফিলার চলতে থাকবে।
    }
  }

  Future<void> _fill() async {
    if (_filling) return;
    FocusManager.instance.primaryFocus?.unfocus();
    _web.runJavaScript(
        "(function(){if(document.activeElement)document.activeElement.blur();})();");
    setState(() {
      _filling = true;
      _done = false;
      _filled = 0;
      _unresolved = [];
    });
    final script = buildFillerScript(_selectedProfile);
    await _web.runJavaScript(script);
  }

  Future<void> _back() async {
    if (await _web.canGoBack()) {
      await _web.goBack();
    } else if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _loadTimer?.cancel();
    _payTimer?.cancel();
    _pinController.dispose();
    super.dispose();
  }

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
            _payPin = pin.pin;
            _payAmount = pin.amount;
            _pinController.text = pin.pin;
            _payStage = 'confirm';
          });
        }
        final ok = SmsPaymentService.parseSuccessSms(body);
        if (ok != null && mounted) {
          _payTimer?.cancel();
          setState(() {
            _payUserId = ok.userId;
            _payPassword = ok.password;
            _payStage = 'paid';
          });
          await widget.controller.savePayment(_designation.id, {
            'userId': ok.userId,
            'password': ok.password,
            'keyword': _payKeyword,
            'feeDeadline': _payDeadline,
            'paid': true,
            'org': widget.circular.org,
            'post': _designation.title,
            'applyUrl': _designation.applyUrl,
          });
          await widget.controller.setApplied(_designation.id, true);
        }
      }
    });
  }

  Future<void> _payStep1() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('pending_fee_keyword', _payKeyword);
    await prefs.setString('pending_fee_designation', _designation.id);
    await SmsPaymentService.drainBodies();
    setState(() => _payStage = 'waitingPin');
    _startPayPolling();
    await _sendSmsOrOpen('$_payKeyword $_payUserId');
  }

  Future<void> _payStep2() async {
    final pin = _pinController.text.trim();
    if (pin.isEmpty) return;
    setState(() {
      _payPin = pin;
      _payStage = 'waitingDone';
    });
    _startPayPolling();
    await _sendSmsOrOpen('$_payKeyword YES $pin');
  }

  /// পূরণের বারের প্রোফাইল বাছাই: ডিফল্ট প্রোফাইলটাই আগে থেকে
  /// বাছা থাকে, expand বাটন চাপলে বাকি প্রোফাইলগুলো তালিকায়
  /// আসে — যেটা বাছা হবে ফর্ম ওই প্রোফাইল দিয়েই ভরবে।
  Widget _profileSelector(ThemeData theme) {
    final selected = _selectedProfile;
    String titleOf(ApplicantProfile p) =>
        p.profileName.trim().isNotEmpty ? p.profileName.trim() : 'প্রোফাইল';
    String subtitleOf(ApplicantProfile p) => [
          if (p.get('nameEn').isNotEmpty) p.get('nameEn'),
          if (p.get('mobile').isNotEmpty) p.get('mobile'),
        ].join(' · ');
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: () =>
              setState(() => _profilesExpanded = !_profilesExpanded),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.person_outline, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'প্রোফাইল: ${titleOf(selected)}'
                        '${selected.isDefault ? ' (ডিফল্ট)' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      if (subtitleOf(selected).isNotEmpty)
                        Text(
                          subtitleOf(selected),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                Text(
                  _profilesExpanded ? 'বন্ধ করুন' : 'সব প্রোফাইল',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Icon(
                  _profilesExpanded
                      ? Icons.expand_less
                      : Icons.expand_more,
                  color: theme.colorScheme.primary,
                ),
              ],
            ),
          ),
        ),
        if (_profilesExpanded) ...[
          const SizedBox(height: 6),
          Container(
            constraints: const BoxConstraints(maxHeight: 200),
            decoration: BoxDecoration(
              border: Border.all(color: theme.colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(12),
            ),
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: [
                for (final p in _profiles)
                  ListTile(
                    dense: true,
                    selected: p.id == selected.id,
                    leading: Icon(
                      p.id == selected.id
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: p.id == selected.id
                          ? theme.colorScheme.primary
                          : null,
                    ),
                    title: Text(
                      '${titleOf(p)}${p.isDefault ? ' (ডিফল্ট)' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: subtitleOf(p).isEmpty
                        ? null
                        : Text(
                            subtitleOf(p),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                    trailing: p.id == selected.id
                        ? const Icon(Icons.check_circle, color: Colors.green)
                        : null,
                    onTap: _filling
                        ? null
                        : () => setState(() {
                              _selectedProfileId = p.id;
                              _profilesExpanded = false;
                              // অন্য প্রোফাইল বাছলে আগের পূরণের
                              // হিসাব এই প্রোফাইলের নয় — নতুন
                              // করে পূরণের বাটন দেখাই।
                              _done = false;
                              _unresolved = [];
                            }),
                  ),
                if (_profiles.length <= 1)
                  const ListTile(
                    dense: true,
                    title: Text('আর কোনো প্রোফাইল নেই'),
                    subtitle: Text(
                        'প্রোফাইল ট্যাব থেকে নতুন প্রোফাইল যোগ করা যাবে।'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'এখানে বাছলে শুধু এই ফর্মেই ওই প্রোফাইল দিয়ে পূরণ হবে, '
            'ডিফল্ট প্রোফাইল বদলাবে না।',
            style: theme.textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }

  Widget _paymentCard(ThemeData theme) {
    return Material(
      color: theme.colorScheme.surface,
      elevation: 6,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _payStage == 'paid'
                  ? 'ফি দেওয়া হয়েছে ✓'
                  : 'আবেদন জমা হয়েছে — এখন ফি দিন',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'User ID: $_payUserId'
              '${_payDeadline != null ? '\nফি দেওয়ার শেষ সময়: $_payDeadline' : ''}'
              '${_payStage == 'paid' && _payPassword != null ? '\nPassword: $_payPassword (ট্র্যাকারে সেভ হয়েছে)' : ''}',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _downloadingCopy ? null : _tapPageDownload,
              icon: Icon(_downloadingCopy
                  ? Icons.hourglass_top
                  : Icons.download),
              label: Text(_downloadingCopy
                  ? 'ডাউনলোড হচ্ছে…'
                  : _copyPdfPath != null
                      ? "Applicant's Copy আবার ডাউনলোড করুন"
                      : "Applicant's Copy ডাউনলোড করুন"),
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50)),
            ),
            const SizedBox(height: 10),
            if (_payStage == '')
              FilledButton.icon(
                onPressed: _payStep1,
                icon: const Icon(Icons.sms),
                label: const Text('SMS দিয়ে ফি দিন (16222)'),
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50)),
              )
            else if (_payStage == 'waitingPin') ...[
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
              ),
            ] else if (_payStage == 'confirm') ...[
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
                    minimumSize: const Size.fromHeight(50)),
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
                          'দ্বিতীয় SMS পাঠানো হয়েছে। ফিরতি SMS এলে User ID ও Password ট্র্যাকারে বসান।')),
                ],
              ),
            if (_payStage != 'paid') ...[
              // নিজস্ব টেলিটক SIM থাকলে টিক দিন — তখন নিচের
              // পেমেন্ট/সহযোগিতার বাটন আর দরকার নেই, লুকিয়ে যাবে।
              CheckboxListTile(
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
            ],
            if (_payStage != 'paid' && !_hasOwnSim) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => PaymentScreen(
                      orgName: widget.circular.org,
                      postTitle: _designation.title,
                      applyUrl: _designation.applyUrl,
                      userId: _payUserId,
                      keyword: _payKeyword,
                      knownFee: int.tryParse(_payAmount ?? ''),
                    ),
                  ),
                ),
                icon: const Icon(Icons.qr_code_2),
                label: const Text('টেলিটক সিম নেই? এখানে পেমেন্ট করুন'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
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


  String get _hostPath {
    final uri = Uri.tryParse(_urlText);
    if (uri == null || uri.host.isEmpty) return _urlText;
    return uri.path.isEmpty || uri.path == '/'
        ? uri.host
        : '${uri.host}${uri.path}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // Chrome-এর মতো টপ বার: পেছনে, তালা + ঠিকানা, রিলোড, মেনু।
            Material(
              color: theme.colorScheme.surface,
              elevation: 1,
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back),
                    onPressed: _back,
                    tooltip: 'পেছনে',
                  ),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.lock, size: 14),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _hostPath,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh),
                    onPressed: () => _web.reload(),
                    tooltip: 'রিলোড',
                  ),
                  PopupMenuButton<String>(
                    onSelected: (v) {
                      if (v == 'reload') _web.reload();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'reload', child: Text('রিলোড')),
                    ],
                  ),
                ],
              ),
            ),
            if (_loadProgress > 0 && _loadProgress < 100)
              LinearProgressIndicator(value: _loadProgress / 100),
            if (_closedNotice)
              Container(
                width: double.infinity,
                color: theme.colorScheme.errorContainer,
                padding: const EdgeInsets.all(12),
                child: const Text(
                  'এই সার্কুলারের আবেদন এখন বন্ধ আছে — সাইটে শুধু আগের সার্কুলার দেখাচ্ছে।',
                  textAlign: TextAlign.center,
                ),
              ),
            if (_autoNote != null)
              Container(
                width: double.infinity,
                color: theme.colorScheme.primaryContainer,
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 8),
                child: Text(
                  _autoNote!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            Expanded(
              child: _webError != null
                  ? WebErrorView(
                      reason: _webError!,
                      url: _urlText.isEmpty ? widget.url : _urlText,
                      onRetry: () {
                        setState(() => _webError = null);
                        _web.reload();
                      },
                    )
                  : Container(
                      color: Colors.white,
                      child: WebViewWidget(controller: _web),
                    ),
            ),
            if (_done && _unresolved.isNotEmpty && !_isPreview)
              Container(
                constraints: const BoxConstraints(maxHeight: 140),
                width: double.infinity,
                color: theme.colorScheme.errorContainer,
                padding: const EdgeInsets.all(12),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('এই ঘরগুলো পূরণ হয়নি — হাতে পূরণ করুন:',
                          style: theme.textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      for (final name in _unresolved) Text('• $name'),
                    ],
                  ),
                ),
              ),
            if (_barHidden &&
                _percent < 100 &&
                _payUserId == null &&
                !_isPreview)
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(right: 10, bottom: 6),
                  child: FloatingActionButton.small(
                    onPressed: () => setState(() => _barHidden = false),
                    tooltip: 'পূরণের বার দেখান',
                    child: const Icon(Icons.expand_less),
                  ),
                ),
              ),
            if (_payUserId != null) _paymentCard(theme),
            // ফিলার বার শুধু আবেদন ফর্ম এলে: বড় %, X/Y, পূরণ বোতাম।
            if (_payUserId == null && !_isPreview && !_barHidden && (_formReady || _filling || _done))
              Material(
              color: theme.colorScheme.surface,
              elevation: 4,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Text('$_percent%',
                            style: theme.textTheme.headlineMedium
                                ?.copyWith(fontWeight: FontWeight.bold)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_total == 0
                                  ? 'ফর্ম খুললে পূরণ শুরু করুন'
                                  : '$_filled/$_total ঘর পূরণ হয়েছে'),
                              const SizedBox(height: 4),
                              LinearProgressIndicator(
                                  value: _total == 0 ? 0 : _filled / _total),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _profileSelector(theme),
                    const SizedBox(height: 10),
                    if (_formReady)
                      FilledButton.icon(
                        onPressed: _filling ? null : _fill,
                        icon: Icon(_filling
                            ? Icons.hourglass_top
                            : Icons.auto_fix_high),
                        label: Text(_filling
                            ? 'পূরণ হচ্ছে…'
                            : _done
                                ? 'আবার পূরণ করুন'
                                : 'প্রোফাইল দিয়ে পূরণ করুন'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                        ),
                      )
                    else
                      Text(
                        'পদ বেছে আবেদন ফর্মে গেলে পূরণের বোতাম আসবে।',
                        style: theme.textTheme.bodyMedium,
                        textAlign: TextAlign.center,
                      ),
                    const SizedBox(height: 6),
                    Text(
                      'সব মিলিয়ে দেখে Submit আপনি নিজেই চাপবেন। ছবি/স্বাক্ষর নিজে বাছুন।',
                      style: theme.textTheme.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
