import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

/// অ্যাপ বন্ধ থাকলেও নতুন সার্কুলারের নোটিফিকেশন পাওয়ার সেটআপ কার্ড।
///
/// Vivo-সহ অনেক ফোনের battery সাশ্রয় background চেক আটকে দেয় —
/// ফলে প্রতি ঘণ্টার চেক চলেই না, নোটিফিকেশন চুপচাপ মিস হয়।
/// এখান থেকে এক ট্যাপে battery "No restrictions" চালু করা যায়,
/// আর autostart চালুর নির্দেশনা দেওয়া আছে (autostart-এর কোনো
/// স্ট্যান্ডার্ড Android API নেই, ফোনের সেটিংস থেকেই করতে হয়)।
class BatteryCard extends StatefulWidget {
  const BatteryCard({super.key});

  @override
  State<BatteryCard> createState() => _BatteryCardState();
}

class _BatteryCardState extends State<BatteryCard> {
  bool? _unrestricted;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final status = await Permission.ignoreBatteryOptimizations.status;
      if (mounted) setState(() => _unrestricted = status.isGranted);
    } catch (_) {
      if (mounted) setState(() => _unrestricted = null);
    }
  }

  // REQUEST_IGNORE_BATTERY_OPTIMIZATIONS permission রাখা হয়নি
  // (Amazon review-তে আপত্তির ঝুঁকি)। সরাসরি system dialog-এর
  // বদলে ব্যবহারকারী নিজে অ্যাপ সেটিংসে গিয়ে Battery-তে
  // "No restrictions" বেছে নেবেন — কার্ডে পথ লেখা আছে।
  Future<void> _request() async {
    try {
      await openAppSettings();
    } catch (_) {}
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final done = _unrestricted == true;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  done ? Icons.battery_charging_full : Icons.battery_alert,
                  color: done ? const Color(0xFF009444) : Colors.orange,
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'অ্যাপ বন্ধ থাকলেও নোটিফিকেশন',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                if (done)
                  const Icon(Icons.check_circle, color: Color(0xFF009444)),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              done
                  ? 'Battery-তে "No restrictions" চালু আছে — অ্যাপ বন্ধ থাকলেও প্রতি ঘণ্টায় নতুন সার্কুলার চেক হবে।'
                  : 'ফোনের battery সাশ্রয় background চেক আটকে দিলে অ্যাপ বন্ধ থাকা অবস্থায় নোটিফিকেশন আসবে না। নিচের বোতামে অ্যাপ সেটিংস খুলে Battery অংশে "No restrictions" বেছে নিন।',
            ),
            if (!done) ...[
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: _request,
                icon: const Icon(Icons.battery_charging_full),
                label: const Text('অ্যাপ সেটিংসে Battery খুলুন'),
              ),
            ],
            const SizedBox(height: 12),
            const Text(
              'Autostart-ও চালু রাখুন (Vivo): Settings → Apps → Job Hub → '
              'Permissions/Autostart-এ গিয়ে Autostart চালু করুন। '
              'কোনো কোনো ফোনে iManager → App manager → Autostart manager '
              'থেকে Job Hub চালু করতে হয়।',
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: () async {
                try {
                  await openAppSettings();
                } catch (_) {}
                await _refresh();
              },
              child: const Text('অ্যাপের সেটিংস খুলুন'),
            ),
          ],
        ),
      ),
    );
  }
}
