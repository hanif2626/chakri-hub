import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

/// Job Hub ডাউনলোডের স্থায়ী লিংক — PDF শেয়ারের লেখায় যায়,
/// যাতে যাকে পাঠানো হলো সে অ্যাপটা পেতে পারে।
const jobHubDownloadLink =
    'https://github.com/hanif2626/chakri-hub/releases/latest';

/// শেয়ারের সাথে যাওয়া লেখা: PDF-এর শিরোনাম + অ্যাপের লিংক।
String pdfShareText(String title) {
  final name = title.trim().isEmpty ? 'সার্কুলার PDF' : title.trim();
  return '$name\n\nJob Hub অ্যাপ ডাউনলোড: $jobHubDownloadLink';
}

/// শেয়ার হওয়া ফাইলের নাম — শিরোনাম থেকে, যাতে প্রাপকের ফোনে
/// "pdf_12345.pdf"-এর বদলে চেনা নামে সেভ হয়।
String pdfShareFileName(String title) {
  var name = title
      .trim()
      .replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (name.length > 80) name = name.substring(0, 80).trim();
  if (name.isEmpty) name = 'Job Hub PDF';
  if (!name.toLowerCase().endsWith('.pdf')) name = '$name.pdf';
  return name;
}

/// ডাউনলোড করা PDF ফাইলটাই শেয়ার করে (শুধু লিংক নয়) —
/// ফোনে ডাউনলোড করা ফাইল যেভাবে শেয়ার হয়, সেভাবেই।
/// সাথে শিরোনাম ও Job Hub অ্যাপের ডাউনলোড লিংক লেখা হিসেবে যায়।
const _stampChannel = MethodChannel('jobhub/pdf_stamp');

/// PDF-এর প্রতিটা পেজের নিচে Job Hub-এর নাম/লোগো/লিংক বসানো
/// কপি বানায় (Android native)। ব্যর্থ হলে আসল ফাইলই ফেরত —
/// শেয়ার কখনো আটকাবে না। অনেক অ্যাপ শেয়ারের লেখা ফেলে দেয়,
/// তাই branding PDF-এর ভেতরেই থাকা দরকার।
Future<String> stampedPdfPath(String path) async {
  try {
    final out = await _stampChannel
        .invokeMethod<String>('stampPdf', {'path': path})
        .timeout(const Duration(seconds: 60));
    return (out == null || out.isEmpty) ? path : out;
  } catch (_) {
    return path;
  }
}

Future<void> sharePdfFile({required String path, required String title}) async {
  final sharePath = await stampedPdfPath(path);
  return SharePlus.instance.share(
    ShareParams(
      files: [
        XFile(sharePath,
            name: pdfShareFileName(title), mimeType: 'application/pdf'),
      ],
      text: pdfShareText(title),
      subject: title.trim().isEmpty ? 'Job Hub PDF' : title.trim(),
    ),
  );
}
