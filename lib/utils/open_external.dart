import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// বাইরের লিংক (ব্রাউজার/WhatsApp/SMS) খোলে। ব্যর্থ হলে চুপ না থেকে
/// বাংলায় কারণ জানায় — বাটন চাপে "কিছুই হলো না" যেন না হয়।
Future<bool> openExternal(
  BuildContext context,
  String? url, {
  bool external = true,
  String failMessage = 'লিংক খোলা যায়নি। ব্রাউজার আছে কিনা দেখে আবার চেষ্টা করুন।',
}) async {
  final uri = (url == null || url.isEmpty) ? null : Uri.tryParse(url);
  var ok = false;
  if (uri != null) {
    try {
      ok = await launchUrl(
        uri,
        mode: external
            ? LaunchMode.externalApplication
            : LaunchMode.platformDefault,
      );
    } catch (_) {
      ok = false;
    }
  }
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(failMessage)),
    );
  }
  return ok;
}
