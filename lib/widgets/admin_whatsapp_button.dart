import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// অ্যাডমিনের WhatsApp নম্বর (আন্তর্জাতিক ফরম্যাট, wa.me-র জন্য)।
const adminWhatsAppNumber = '8801788196143';

/// টেলিটক সিম না থাকলে অ্যাডমিনের সাথে WhatsApp-এ যোগাযোগ।
/// তৈরি মেসেজে প্রতিষ্ঠান, পদ ও User ID ফরম্যাটসহ থাকে।
Future<void> openAdminWhatsApp({
  String? org,
  String? post,
  String? userId,
}) async {
  final lines = <String>[
    'আসসালামু আলাইকুম, আমার টেলিটক সিম নেই। আবেদনের ফি দেওয়ার ব্যাপারে সাহায্য চাই।',
    if (org != null && org.isNotEmpty) 'প্রতিষ্ঠান: $org',
    if (post != null && post.isNotEmpty) 'পদ: $post',
    if (userId != null && userId.isNotEmpty) 'User ID: $userId',
  ];
  final uri = Uri.parse(
      'https://wa.me/$adminWhatsAppNumber?text=${Uri.encodeComponent(lines.join('\n'))}');
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// "টেলিটক সিম নেই? অ্যাডমিনের সাথে যোগাযোগ করুন" বাটন।
class AdminWhatsAppButton extends StatelessWidget {
  final String? org;
  final String? post;
  final String? userId;
  const AdminWhatsAppButton({super.key, this.org, this.post, this.userId});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: () => openAdminWhatsApp(org: org, post: post, userId: userId),
      icon: const Icon(Icons.chat, color: Color(0xFF25D366)),
      label: const Text('টেলিটক সিম নেই? অ্যাডমিনের সাথে যোগাযোগ করুন'),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        side: const BorderSide(color: Color(0xFF25D366)),
      ),
    );
  }
}
