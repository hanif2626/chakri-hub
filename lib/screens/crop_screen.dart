import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

/// ছবি/স্বাক্ষর ক্রপ: ব্যবহারকারী নিজে অংশ বেছে নেন (নির্দিষ্ট অনুপাতের
/// বাক্স টেনে সরানো/বড়-ছোট করা যায়), তারপর অ্যাপ শুধু মাপ ঠিক করে
/// (ছবি 300×300, স্বাক্ষর 300×80, JPG) নতুন কপি সেভ করে।
/// আসল ফাইল কখনো বদলায় না।
class CropScreen extends StatefulWidget {
  final String sourcePath;
  final bool isSignature;
  const CropScreen({
    super.key,
    required this.sourcePath,
    required this.isSignature,
  });

  @override
  State<CropScreen> createState() => _CropScreenState();
}

class _CropScreenState extends State<CropScreen> {
  img.Image? _image;
  String? _error;
  bool _saving = false;

  // ক্রপ বাক্স: ছবির অনুপাতে (0..1) বাম/উপর/প্রস্থ
  double _left = 0.15;
  double _top = 0.15;
  double _widthFrac = 0.7;

  double get _aspect => widget.isSignature ? 300 / 80 : 1.0;
  int get _outW => 300;
  int get _outH => widget.isSignature ? 80 : 300;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final bytes = await File(widget.sourcePath).readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) throw 'ছবি পড়া যায়নি';
      if (mounted) setState(() => _image = img.bakeOrientation(decoded));
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  double get _heightFrac {
    final image = _image;
    if (image == null) return 0.5;
    return _widthFrac * image.width / _aspect / image.height;
  }

  void _clamp() {
    _widthFrac = _widthFrac.clamp(0.15, 1.0);
    final h = _heightFrac;
    if (h > 1.0) {
      _widthFrac *= 1.0 / h;
    }
    _left = _left.clamp(0.0, 1.0 - _widthFrac);
    _top = _top.clamp(0.0, math.max(0.0, 1.0 - _heightFrac));
  }

  Future<void> _save() async {
    final image = _image;
    if (image == null || _saving) return;
    setState(() => _saving = true);
    try {
      _clamp();
      final x = (_left * image.width).round();
      final y = (_top * image.height).round();
      final w = (_widthFrac * image.width).round();
      final h = (_heightFrac * image.height).round();
      final cropped = img.copyCrop(image, x: x, y: y, width: w, height: h);
      final resized = img.copyResize(cropped, width: _outW, height: _outH);
      // সাদা পটভূমিতে বসাই, যাতে স্বচ্ছ অংশ কালো না হয়।
      final canvas = img.Image(width: _outW, height: _outH);
      img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
      img.compositeImage(canvas, resized);
      final jpg = img.encodeJpg(canvas, quality: 92);
      final dir = await getApplicationDocumentsDirectory();
      final name = widget.isSignature ? 'signature' : 'photo';
      // প্রতিবার নতুন নাম, নাহলে একই পাথে পুরনো ছবি ক্যাশ থেকে দেখায়।
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final file = File(
          '${dir.path}/${name}_${_outW}x$_outH}_$stamp.jpg');
      await file.writeAsBytes(jpg, flush: true);
      if (mounted) Navigator.of(context).pop(file.path);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('সেভ করা যায়নি: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isSignature
            ? 'স্বাক্ষরের অংশ বাছুন (300×80)'
            : 'ছবির অংশ বাছুন (300×300)'),
      ),
      body: _error != null
          ? Center(child: Text(_error!))
          : image == null
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                          'বাক্সটা টেনে সরান, স্লাইডারে বড়-ছোট করুন। আসল ফাইল অক্ষত থাকবে, নতুন কপি সেভ হবে।'),
                    ),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final scale = math.min(
                            constraints.maxWidth / image.width,
                            constraints.maxHeight / image.height,
                          );
                          final dispW = image.width * scale;
                          final dispH = image.height * scale;
                          _clamp();
                          return Center(
                            child: SizedBox(
                              width: dispW,
                              height: dispH,
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    child: Image.file(
                                      File(widget.sourcePath),
                                      fit: BoxFit.fill,
                                    ),
                                  ),
                                  Positioned(
                                    left: _left * dispW,
                                    top: _top * dispH,
                                    width: _widthFrac * dispW,
                                    height: _heightFrac * dispH,
                                    child: GestureDetector(
                                      onPanUpdate: (details) {
                                        setState(() {
                                          _left += details.delta.dx / dispW;
                                          _top += details.delta.dy / dispH;
                                          _clamp();
                                        });
                                      },
                                      child: Container(
                                        decoration: BoxDecoration(
                                          border: Border.all(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .primary,
                                            width: 3,
                                          ),
                                          color: Colors.white24,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          const Icon(Icons.zoom_out),
                          Expanded(
                            child: Slider(
                              value: _widthFrac.clamp(0.15, 1.0),
                              min: 0.15,
                              max: 1.0,
                              onChanged: (v) => setState(() {
                                _widthFrac = v;
                                _clamp();
                              }),
                            ),
                          ),
                          const Icon(Icons.zoom_in),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: FilledButton.icon(
                        onPressed: _saving ? null : _save,
                        icon: const Icon(Icons.check),
                        label: Text(_saving
                            ? 'সেভ হচ্ছে…'
                            : 'এই অংশটাই সেভ করুন ($_outW×$_outH JPG)'),
                        style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(50)),
                      ),
                    ),
                  ],
                ),
    );
  }
}
