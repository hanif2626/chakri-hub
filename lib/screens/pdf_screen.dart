import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// সার্কুলারের বিজ্ঞপ্তি PDF অ্যাপের ভেতরেই খোলে — ব্রাউজারে 404 দেখার ঝামেলা নেই।
class PdfScreen extends StatefulWidget {
  final String title;
  final String url;
  const PdfScreen({super.key, required this.title, required this.url});

  @override
  State<PdfScreen> createState() => _PdfScreenState();
}

class _PdfScreenState extends State<PdfScreen> {
  String? _path;
  String? _error;
  double? _progress;
  int _pages = 0;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
      _path = null;
      _progress = 0;
    });
    try {
      final dir = Directory('${(await getTemporaryDirectory()).path}/circular_pdf');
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
          ..headers['accept'] = 'application/pdf,*/*;q=0.8'
          ..headers['referer'] = 'https://alljobs.teletalk.com.bd/';
        final res = await client.send(req).timeout(const Duration(seconds: 30));
        if (res.statusCode != 200) throw 'সার্ভার থেকে PDF পাওয়া যায়নি';
        final total = res.contentLength ?? 0;
        final bytes = <int>[];
        await for (final chunk in res.stream.timeout(const Duration(seconds: 40))) {
          bytes.addAll(chunk);
          if (bytes.length >= 5 &&
              String.fromCharCodes(bytes.take(5)) != '%PDF-') {
            throw 'এই লিংকে PDF নেই';
          }
          if (mounted && total > 0) {
            setState(() => _progress = bytes.length / total);
          }
        }
        if (bytes.length < 100) throw 'PDF নামানো যায়নি';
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
        title: Text(
          _pages > 0 ? '${widget.title} — পৃষ্ঠা ${_page + 1}/$_pages' : widget.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.open_in_browser),
            tooltip: 'ব্রাউজারে খুলুন',
            onPressed: _openBrowser,
          ),
        ],
      ),
      body: _body(),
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
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Card(
            elevation: 2,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.picture_as_pdf,
                      size: 36,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text('সার্কুলার PDF নামানো হচ্ছে',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Text(
                    pct > 0 ? '$pct% হয়েছে' : 'একটু অপেক্ষা করুন…',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 16),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: pct > 0 ? _progress : null,
                      minHeight: 10,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return PDFView(
      filePath: _path!,
      enableSwipe: true,
      swipeHorizontal: false,
      autoSpacing: true,
      pageFling: false,
      onRender: (n) {
        if (mounted) setState(() => _pages = n ?? 0);
      },
      onPageChanged: (p, n) {
        if (mounted) {
          setState(() {
            _page = p ?? 0;
            _pages = n ?? _pages;
          });
        }
      },
      onError: (e) {
        if (mounted) setState(() => _error = 'PDF দেখানো যায়নি');
      },
    );
  }
}
