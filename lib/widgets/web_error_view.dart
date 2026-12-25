import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../utils/open_external.dart';

/// WebView ভুলের বাংলা কারণ। কালো/ফাঁকা পর্দা কখনো নয় —
/// ব্যবহারকারী যেন বোঝেন সাইটের সমস্যা নাকি নেটের।
String webErrorReason(WebResourceError? error) {
  final code = error?.errorCode ?? 0;
  final desc = (error?.description ?? '').toLowerCase();
  if (desc.contains('host_lookup') || desc.contains('name_not_resolved') ||
      desc.contains('err_name') || code == -2) {
    return 'সাইটটা খুঁজে পাওয়া যাচ্ছে না। সাইট বন্ধ থাকতে পারে, '
        'অথবা আপনার ইন্টারনেট সংযোগে সমস্যা হতে পারে।';
  }
  if (desc.contains('timed_out') || desc.contains('timeout') || code == -8) {
    return 'সাইট সাড়া দিচ্ছে না — অনেকক্ষণ ধরে লোড হচ্ছে না। '
        'সাইটে ভিড় থাকতে পারে, অথবা নেট ধীর হতে পারে।';
  }
  if (desc.contains('connect') || desc.contains('internet_disconnected') ||
      code == -6 || code == -7) {
    return 'সাইটের সাথে যোগাযোগ হচ্ছে না। ইন্টারনেট চালু আছে '
        'কিনা দেখে আবার চেষ্টা করুন।';
  }
  if (desc.contains('ssl') || desc.contains('certificate')) {
    return 'সাইটের নিরাপত্তা যাচাইয়ে সমস্যা হয়েছে, তাই পেজটা '
        'খোলা যাচ্ছে না।';
  }
  return 'পেজটা লোড হয়নি। সাইট বন্ধ থাকতে পারে, অথবা '
      'ইন্টারনেটে সমস্যা হতে পারে।';
}

/// ওয়েব পেজ না খুললে এই পর্দা: কারণ + আবার চেষ্টা + ব্রাউজারে খুলুন।
class WebErrorView extends StatelessWidget {
  final String reason;
  final String? url;
  final VoidCallback onRetry;
  const WebErrorView(
      {super.key, required this.reason, required this.url,
      required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.surface,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off_outlined, size: 56,
                  color: theme.colorScheme.error),
              const SizedBox(height: 16),
              Text('ওয়েবসাইট খুলছে না',
                  style: theme.textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(reason, textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium),
              if (url != null && url!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(Uri.tryParse(url!)?.host ?? url!,
                    style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant)),
              ],
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('আবার চেষ্টা করুন'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => openExternal(context, url),
                icon: const Icon(Icons.open_in_browser_outlined),
                label: const Text('ব্রাউজারে খুলুন'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
