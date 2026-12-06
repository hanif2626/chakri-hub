import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../app_controller.dart';
import '../models/models.dart';
import '../services/filler_script.dart';

/// Chrome-এর মতো full-screen ইন-অ্যাপ ব্রাউজার + ধাপে ধাপে ফর্ম ফিলার।
/// Submit ব্যবহারকারী নিজে করেন; CAPTCHA-তে হাত দেওয়া হয় না।
class ApplyFillerScreen extends StatefulWidget {
  final AppController controller;
  final Circular circular;
  final Designation designation;
  final String url;
  const ApplyFillerScreen({
    super.key,
    required this.controller,
    required this.circular,
    required this.designation,
    required this.url,
  });

  @override
  State<ApplyFillerScreen> createState() => _ApplyFillerScreenState();
}

class _ApplyFillerScreenState extends State<ApplyFillerScreen> {
  late final WebViewController _web;
  String _urlText = '';
  int _loadProgress = 0;
  bool _filling = false;
  bool _done = false;
  bool _formReady = false;
  int _filled = 0;
  int _total = 0;
  List<String> _unresolved = [];

  int get _percent => _total == 0 ? 0 : ((_filled / _total) * 100).round();

  @override
  void initState() {
    super.initState();
    _urlText = widget.url;
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        'FillerProgress',
        onMessageReceived: _onProgress,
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
              });
            }
          },
          onPageFinished: (u) async {
            if (mounted) setState(() => _urlText = u);
            _web.runJavaScript(
              "(function(){var sw2=window.screen.width||window.innerWidth;var kids=document.body?document.body.children:[];var minL=1e9,maxR=0;for(var i=0;i<kids.length;i++){var r=kids[i].getBoundingClientRect();if(r.width>0){if(r.left<minL)minL=r.left;if(r.right>maxR)maxR=r.right;}}var cw=maxR-minL;if(cw<50)cw=Math.max(document.documentElement.scrollWidth||0,document.body?document.body.scrollWidth:0);if(cw>50){var m=document.querySelector('meta[name=viewport]');if(!m){m=document.createElement('meta');m.name='viewport';document.head.appendChild(m);}m.content='width='+Math.round(cw)+', initial-scale='+(sw2/cw)+', maximum-scale=3, user-scalable=yes';if(document.body)document.body.style.margin='0';}})();",
            );
            try {
              final r = await _web.runJavaScriptReturningResult(
                "(function(){var n=document.querySelectorAll('input,select,textarea').length;var t=(document.body?document.body.innerText:'').toLowerCase();return n>=10 && (t.indexOf('applicant')>=0 || t.indexOf('application form')>=0);})()",
              );
              if (mounted) {
                setState(() => _formReady = r.toString() == 'true');
              }
            } catch (_) {}
          },
          onNavigationRequest: (req) {
            final scheme = Uri.tryParse(req.url)?.scheme ?? '';
            if (scheme == 'http' || scheme == 'https') {
              return NavigationDecision.navigate;
            }
            return NavigationDecision.prevent;
          },
        ),
      );
    final platform = _web.platform;
    if (platform is AndroidWebViewController) {
      platform.setUseWideViewPort(true);
      platform.setOnShowFileSelector((params) async {
        final saved = widget.controller.documents
            .where((d) =>
                d.path.isNotEmpty &&
                (d.type.contains('ছবি') || d.type.contains('স্বাক্ষর')))
            .toList();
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
          if (chosen != null && chosen.isNotEmpty) return [chosen];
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
        return paths;
      });
    }
    final uri = Uri.tryParse(widget.url);
    if (uri != null) _web.loadRequest(uri);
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
      });
    } catch (_) {
      // ভুল বার্তা উপেক্ষা — ফিলার চলতে থাকবে।
    }
  }

  Future<void> _fill() async {
    if (_filling) return;
    setState(() {
      _filling = true;
      _done = false;
      _filled = 0;
      _unresolved = [];
    });
    final script = buildFillerScript(widget.controller.defaultProfile);
    await _web.runJavaScript(script);
  }

  Future<void> _back() async {
    if (await _web.canGoBack()) {
      await _web.goBack();
    } else if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _openInChrome() async {
    final uri = Uri.tryParse(_urlText.isNotEmpty ? _urlText : widget.url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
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
                      if (v == 'chrome') _openInChrome();
                      if (v == 'reload') _web.reload();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                          value: 'chrome', child: Text('Chrome-এ খুলুন')),
                      PopupMenuItem(value: 'reload', child: Text('রিলোড')),
                    ],
                  ),
                ],
              ),
            ),
            if (_loadProgress > 0 && _loadProgress < 100)
              LinearProgressIndicator(value: _loadProgress / 100),
            Expanded(child: WebViewWidget(controller: _web)),
            if (_done && _unresolved.isNotEmpty)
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
            // ফিলার বার শুধু আবেদন ফর্ম এলে: বড় %, X/Y, পূরণ বোতাম।
            if (_formReady || _filling || _done)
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
