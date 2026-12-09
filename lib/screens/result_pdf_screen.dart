import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:url_launcher/url_launcher.dart';

/// রেজাল্ট PDF viewer — ভেতরে রোল নম্বর খোঁজা যায় (highlightসহ)।
/// বাংলা ও ইংরেজি অঙ্ক দুই রূপেই একসাথে খোঁজে।
class ResultPdfScreen extends StatefulWidget {
  final String title;
  final String url;
  const ResultPdfScreen({super.key, required this.title, required this.url});

  @override
  State<ResultPdfScreen> createState() => _ResultPdfScreenState();
}

class _ResultPdfScreenState extends State<ResultPdfScreen> {
  final _controller = PdfViewerController();
  late final _searcher = PdfTextSearcher(_controller)..addListener(_update);
  final _rollController = TextEditingController();
  String? _path;
  String? _error;
  double? _progress;
  bool _searched = false;

  void _update() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searcher.removeListener(_update);
    _searcher.dispose();
    _rollController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
      _path = null;
      _progress = 0;
    });
    try {
      final dir =
          Directory('${(await getTemporaryDirectory()).path}/result_pdf');
      if (!await dir.exists()) await dir.create(recursive: true);
      var h = 5381;
      for (final c in widget.url.codeUnits) {
        h = ((h * 33) ^ c) & 0x7fffffff;
      }
      final file = File('${dir.path}/pdf_$h.pdf');
      if (await file.exists() && await file.length() > 1024) {
        if (mounted) setState(() => _path = file.path);
        return;
      }
      final client = http.Client();
      try {
        final req = http.Request('GET', Uri.parse(widget.url))
          ..headers['user-agent'] =
              'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/120 Mobile Safari/537.36'
          ..headers['accept'] = 'application/pdf,*/*;q=0.8';
        final res = await client.send(req).timeout(const Duration(seconds: 30));
        if (res.statusCode != 200) throw 'সার্ভার থেকে পিডিএফ পাওয়া যায়নি';
        final total = res.contentLength ?? 0;
        final bytes = <int>[];
        await for (final chunk
            in res.stream.timeout(const Duration(seconds: 60))) {
          bytes.addAll(chunk);
          if (bytes.length >= 5 &&
              String.fromCharCodes(bytes.take(5)) != '%PDF-') {
            throw 'এই লিংকে পিডিএফ নেই';
          }
          if (mounted && total > 0) {
            setState(() => _progress = bytes.length / total);
          }
        }
        if (bytes.length < 100) throw 'পিডিএফ নামানো যায়নি';
        await file.writeAsBytes(bytes, flush: true);
        if (mounted) setState(() => _path = file.path);
      } finally {
        client.close();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  /// রোলের প্রতিটি অঙ্ক বাংলা/ইংরেজি দুই রূপেই মিলবে এমন pattern।
  Pattern _rollPattern(String roll) {
    const bn = '০১২৩৪৫৬৭৮৯';
    final buffer = StringBuffer();
    for (final ch in roll.trim().split('')) {
      final enIndex = '0123456789'.indexOf(ch);
      final bnIndex = bn.indexOf(ch);
      if (enIndex >= 0) {
        buffer.write('[$ch${bn[enIndex]}]');
      } else if (bnIndex >= 0) {
        buffer.write('[$bnIndex$ch]');
      } else {
        buffer.write(RegExp.escape(ch));
      }
    }
    return RegExp(buffer.toString());
  }

  void _search() {
    final roll = _rollController.text.trim();
    if (roll.isEmpty || _path == null) return;
    setState(() => _searched = true);
    _searcher.startTextSearch(_rollPattern(roll), caseInsensitive: true);
  }

  Future<void> _openBrowser() async {
    final uri = Uri.tryParse(widget.url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            icon: const Icon(Icons.open_in_browser),
            tooltip: 'ব্রাউজারে খুলুন',
            onPressed: _openBrowser,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _rollController,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _search(),
                    decoration: const InputDecoration(
                      labelText: 'রোল নম্বর লিখুন',
                      hintText: 'যেমন: ১২৩৪৫৬',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(onPressed: _search, child: const Text('খুঁজুন')),
              ],
            ),
          ),
          if (_searched)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'মিল পেলে হাইলাইট হয়ে দেখাবে। স্ক্যান করা পিডিএফে লেখা '
                      'খোঁজা যায় না — রোল না পাওয়া মানেই ফেল নয়, '
                      'চোখে দেখে নিন।',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.keyboard_arrow_up),
                    tooltip: 'আগের মিল',
                    onPressed: () => _searcher.goToPrevMatch(),
                  ),
                  IconButton(
                    icon: const Icon(Icons.keyboard_arrow_down),
                    tooltip: 'পরের মিল',
                    onPressed: () => _searcher.goToNextMatch(),
                  ),
                ],
              ),
            ),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  Widget _body() {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.picture_as_pdf_outlined, size: 54),
              const SizedBox(height: 14),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh),
                label: const Text('আবার চেষ্টা করুন'),
              ),
              TextButton(
                onPressed: _openBrowser,
                child: const Text('ব্রাউজারে খুলুন'),
              ),
            ],
          ),
        ),
      );
    }
    if (_path == null) {
      final pct = ((_progress ?? 0) * 100).round();
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 14),
            Text(pct > 0 ? 'রেজাল্ট পিডিএফ নামানো হচ্ছে — $pct%' : 'একটু অপেক্ষা করুন…'),
          ],
        ),
      );
    }
    return PdfViewer.file(
      _path!,
      controller: _controller,
      params: PdfViewerParams(
        pagePaintCallbacks: [_searcher.pageTextMatchPaintCallback],
      ),
    );
  }
}
