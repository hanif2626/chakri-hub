import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:path_provider/path_provider.dart';

import '../services/pdf_download.dart';
import '../services/pdf_share.dart';
import '../utils/open_external.dart';


/// সার্কুলার PDF খোলার একটাই পথ — Home আর Tracker দুটোই এটা ব্যবহার করে।
/// চাপ দিলেই loading পর্দা আসে (নীরব অপেক্ষা নয়), লিংক খোঁজা শেষ হলে
/// PDF অ্যাপের ভেতরে খোলে; লিংক না মিললে/ব্যর্থ হলে বাংলায় কারণ জানায়।
Future<void> openCircularPdf(
  BuildContext context, {
  required String title,
  required List<int> primaryIds,
  required Future<String?> Function(int primaryId) fetchAdvertisementUrl,
  String? fallbackUrl,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 18),
            Expanded(child: Text('সার্কুলার PDF খোঁজা হচ্ছে…')),
          ],
        ),
      ),
    ),
  );
  String? url;
  try {
    final ids = primaryIds.where((id) => id != 0).toList();
    if (ids.isNotEmpty) {
      // বিজ্ঞপ্তি পুরো সার্কুলারের একটাই — প্রথম পদেই সাধারণত মেলে।
      url = await fetchAdvertisementUrl(ids.first);
      if (url == null && ids.length > 1) {
        // প্রথমে না মিললে বাকিগুলো একসাথে খোঁজা হয়, একে একে নয়।
        final rest = await Future.wait(ids.skip(1).map(fetchAdvertisementUrl));
        for (final u in rest) {
          if (u != null) {
            url = u;
            break;
          }
        }
      }
    }
  } catch (_) {
    url = null;
  }
  if (navigator.canPop()) navigator.pop();
  if (!context.mounted) return;
  url ??= (fallbackUrl != null && fallbackUrl.isNotEmpty) ? fallbackUrl : null;
  if (url == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
            'সার্কুলার PDF-এর লিংক পাওয়া যায়নি। নেট চালু করে আবার চেষ্টা করুন।'),
      ),
    );
    return;
  }
  if (url.toLowerCase().contains('.pdf')) {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PdfScreen(title: title, url: url!)),
    );
    return;
  }
  await openExternal(
    context,
    url,
    failMessage: 'PDF-এর পেজ খোলা যায়নি। ব্রাউজার আছে কিনা দেখুন।',
  );
}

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
      final bytes = await PdfDownload.fetch(
        widget.url,
        onProgress: (v) {
          if (mounted) setState(() => _progress = v);
        },
      );
      await file.writeAsBytes(bytes, flush: true);
      if (mounted) setState(() => _path = file.path);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  Future<void> _sharePdf() async {
    final path = _path;
    if (path == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('PDF নামানো শেষ হলে শেয়ার করা যাবে।')),
      );
      return;
    }
    try {
      await sharePdfFile(path: path, title: widget.title);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('PDF শেয়ার হয়নি: $e')),
        );
      }
    }
  }

  Future<void> _openBrowser() => openExternal(
        context,
        widget.url,
        failMessage: 'ব্রাউজারে খোলা যায়নি। ব্রাউজার আছে কিনা দেখুন।',
      );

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
            icon: const Icon(Icons.share),
            tooltip: 'PDF শেয়ার করুন',
            onPressed: _sharePdf,
          ),
          IconButton(
            icon: const Icon(Icons.open_in_browser),
            tooltip: 'ব্রাউজারে খুলুন',
            onPressed: _openBrowser,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: const Text(
              'উৎস: Teletalk AllJobs',
              style: TextStyle(fontWeight: FontWeight.w600),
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
