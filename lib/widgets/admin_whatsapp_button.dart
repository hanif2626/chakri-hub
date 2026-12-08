import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// অ্যাডমিনের WhatsApp নম্বর (আন্তর্জাতিক ফরম্যাট, wa.me-র জন্য)।
const adminWhatsAppNumber = '8801788196143';

/// Teletalk সাইটের subdomain থেকে প্রতিষ্ঠানের সংক্ষিপ্ত কোড।
/// যেমন: https://ndr.teletalk.com.bd/ → "NDR"।
String orgCodeFromUrl(String? applyUrl) {
  if (applyUrl == null || applyUrl.isEmpty) return '';
  var host = Uri.tryParse(applyUrl)?.host ?? '';
  if (host.isEmpty) {
    // scheme ছাড়া লেখা থাকলে host অংশটা আলাদা করে নাও।
    host = applyUrl.split('/').first;
  }
  final parts = host.split('.');
  if (parts.length >= 3 &&
      parts[parts.length - 3] == 'teletalk' &&
      parts[parts.length - 2] == 'com' &&
      parts.last == 'bd') {
    return parts.first.toUpperCase();
  }
  return '';
}

/// টেলিটক সিম না থাকলে অ্যাডমিনের সাথে WhatsApp-এ যোগাযোগ।
/// মেসেজে শুধু আবেদনের ফরম্যাটসহ User ID যায়, যেমন: "NDR TCH526A"।
Future<void> openAdminWhatsApp({
  String? applyUrl,
  String? userId,
}) async {
  final code = orgCodeFromUrl(applyUrl);
  final id = userId?.trim() ?? '';
  final head = [if (code.isNotEmpty) code, if (id.isNotEmpty) id].join(' ');
  final text = head.isEmpty
      ? 'আবেদনে সহযোগিতা প্রয়োজন'
      : '$head\nআবেদনে সহযোগিতা প্রয়োজন';
  final uri = Uri.parse(
      'https://wa.me/$adminWhatsAppNumber?text=${Uri.encodeComponent(text)}');
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// "টেলিটক সিম নেই? অ্যাডমিনের সাথে যোগাযোগ করুন" বাটন।
class AdminWhatsAppButton extends StatelessWidget {
  final String? applyUrl;
  final String? userId;
  const AdminWhatsAppButton({super.key, this.applyUrl, this.userId});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: () => openAdminWhatsApp(applyUrl: applyUrl, userId: userId),
      icon: const Icon(Icons.chat, color: Color(0xFF25D366)),
      label: const Text('টেলিটক সিম নেই? অ্যাডমিনের সাথে যোগাযোগ করুন'),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        side: const BorderSide(color: Color(0xFF25D366)),
      ),
    );
  }
}
