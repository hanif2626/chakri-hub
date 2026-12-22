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
Future<void> sharePdfFile({required String path, required String title}) {
  return SharePlus.instance.share(
    ShareParams(
      files: [
        XFile(path, name: pdfShareFileName(title), mimeType: 'application/pdf'),
      ],
      text: pdfShareText(title),
      subject: title.trim().isEmpty ? 'Job Hub PDF' : title.trim(),
    ),
  );
}
