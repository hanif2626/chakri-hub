import 'package:flutter/material.dart';

import '../app_controller.dart';
import '../services/background_tasks.dart';

/// নীতিতে সম্মতির পর একবারই আসে: অটো ব্যাকাপ চালু করার পর্দা।
/// প্রতিদিন/সাপ্তাহিক/মাসিক বাছলে Gmail বাছাই আসে; না চাইলে
/// সোজা অ্যাপে। পরে Settings থেকেও বদলানো যায়।
class AutoBackupScreen extends StatefulWidget {
  final AppController controller;
  final VoidCallback onDone;
  const AutoBackupScreen(
      {super.key, required this.controller, required this.onDone});

  @override
  State<AutoBackupScreen> createState() => _AutoBackupScreenState();
}

class _AutoBackupScreenState extends State<AutoBackupScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _choose(int days) async {
    setState(() { _busy = true; _error = null; });
    try {
      // Gmail বাছাই + প্রথম ব্যাকাপ এখনই, তারপর ব্যবধান সেভ।
      await widget.controller.driveBackupNow();
      await widget.controller.setDriveAutoBackupIntervalDays(days);
      await widget.controller.setDriveAutoBackupEnabled(true);
      // background কাজ এখনই নিবন্ধন: নইলে পরের অ্যাপ খোলার আগে
      // অ্যাপ বন্ধ থাকলে ব্যাকআপ হতো না। নিবন্ধন ব্যর্থ হলেও
      // ব্যাকআপ চালু আছে; কারণ Settings-এ দেখা যাবে ও পরের
      // অ্যাপ খোলায় আবার চেষ্টা হবে।
      try {
        await registerDriveAutoBackupTask(settingsChanged: true);
      } catch (_) {}
      widget.onDone();
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'চালু করা যায়নি: $e\n'
              'পরে Settings থেকেও চালু করতে পারবেন।';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(Icons.cloud_upload_outlined, size: 64,
                  color: theme.colorScheme.primary),
              const SizedBox(height: 16),
              Text('অটো ব্যাকাপ চালু করুন',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text('আপনার তথ্য আপনার নিজের Gmail-এই থাকবে',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 8),
              Text('ফোন বদলালে বা অ্যাপ মুছে গেলে একই Gmail দিয়ে '
                  'সব তথ্য ফেরত আসবে।',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(_error!, textAlign: TextAlign.center,
                    style: TextStyle(color: theme.colorScheme.error)),
              ],
              const SizedBox(height: 28),
              FilledButton(
                onPressed: _busy ? null : () => _choose(1),
                child: const Text('প্রতিদিন'),
              ),
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: _busy ? null : () => _choose(7),
                child: const Text('সাপ্তাহিক'),
              ),
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: _busy ? null : () => _choose(30),
                child: const Text('মাসিক'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _busy ? null : widget.onDone,
                child: const Text('চালু করব না'),
              ),
              if (_busy) ...[
                const SizedBox(height: 20),
                const Center(child: CircularProgressIndicator()),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
