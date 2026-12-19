import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_controller.dart';
import '../services/update_service.dart';
import '../utils/open_external.dart';

/// নতুন আপডেট থাকলে অ্যাপ খুললেই প্রথমে এই পেজ আসে।
/// ডাউনলোড দ্রুত চলে এবং অগ্রগতি % সুন্দরভাবে দেখায়।
class UpdateScreen extends StatefulWidget {
  final UpdateInfo info;
  final VoidCallback onSkip;
  const UpdateScreen({super.key, required this.info, required this.onSkip});

  @override
  State<UpdateScreen> createState() => _UpdateScreenState();
}

class _UpdateScreenState extends State<UpdateScreen> {
  DownloadProgress? _progress;
  bool _downloading = false;
  String? _error;
  StreamSubscription<DownloadProgress>? _sub;

  static const _installChannel = MethodChannel('jobhub/install');

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  String _mb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);

  Future<void> _startDownload() async {
    setState(() {
      _downloading = true;
      _error = null;
      _progress = null;
    });
    String? donePath;
    _sub = UpdateService()
        .downloadApk(widget.info, onDone: (p) => donePath = p)
        .listen(
      (p) => setState(() => _progress = p),
      onError: (Object e) => setState(() {
        _downloading = false;
        _error = 'ডাউনলোড হয়নি। আবার চেষ্টা করুন, অথবা পরে করুন।';
      }),
      onDone: () async {
        setState(() => _downloading = false);
        if (donePath != null) await _install(donePath!);
      },
    );
  }

  Future<void> _install(String path) async {
    try {
      final ok = await _installChannel.invokeMethod<bool>(
          'installApk', {'path': path});
      if (ok == true) return;
    } catch (_) {}
    // বিকল্প: ব্রাউজারে ডাউনলোড লিংক খোলা
    if (mounted) {
      await openExternal(
        context,
        widget.info.apkUrl,
        failMessage: 'ডাউনলোড লিংক খোলা যায়নি। ব্রাউজার আছে কিনা দেখুন।',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percent = _progress?.percent;
    final fraction = _progress?.fraction;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Icon(Icons.system_update,
                  size: 72, color: theme.colorScheme.primary),
              const SizedBox(height: 16),
              Text(
                'নতুন আপডেট এসেছে',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                'সংস্করণ ${bnNum(widget.info.version)}',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              if (widget.info.notes.isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(widget.info.notes,
                      style: theme.textTheme.bodyMedium),
                ),
              ],
              const SizedBox(height: 32),
              if (_downloading || _progress != null) ...[
                Text(
                  percent == null ? 'ডাউনলোড হচ্ছে…' : '${bnNum(percent)}%',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.displayMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: LinearProgressIndicator(
                    value: fraction,
                    minHeight: 14,
                    backgroundColor:
                        theme.colorScheme.surfaceContainerHighest,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  _progress == null
                      ? ''
                      : '${bnNum(_mb(_progress!.received))} MB'
                          '${_progress!.total == null ? '' : ' / ${bnNum(_mb(_progress!.total!))} MB'}'
                          '  •  ${bnNum(_mb(_progress!.bytesPerSecond.round()))} MB/s',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 24),
              ],
              if (_error != null) ...[
                Text(_error!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: theme.colorScheme.error)),
                const SizedBox(height: 16),
              ],
              FilledButton.icon(
                onPressed: _downloading ? null : _startDownload,
                icon: const Icon(Icons.download),
                label: Text(_downloading ? 'ডাউনলোড হচ্ছে…' : 'আপডেট করুন'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _downloading ? null : widget.onSkip,
                child: const Text('পরে করব'),
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }
}
