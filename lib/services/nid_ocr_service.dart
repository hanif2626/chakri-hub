import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// NID কার্ডের ছবি থেকে তথ্য পড়া — পুরোপুরি ফোনের ভেতরে (on-device),
/// ছবি বা তথ্য কোনো সার্ভারে যায় না।
///
/// সৎ সীমা: ML Kit বাংলা হরফ পড়তে পারে না (Latin/Chinese/Devanagari/
/// Japanese/Korean শুধু)। তাই ইংরেজি নাম, জন্মতারিখ আর NID নম্বর
/// scan-এ আসে; বাংলা নাম/পিতা/মাতার নাম review পর্দায় নিজে লিখে
/// নিতে হয়। Parser-এ বাংলা লেবেলের ব্যবস্থা রাখা আছে, ভবিষ্যতে
/// বাংলা OCR এলে একই পথে কাজ করবে।
class NidOcrService {
  /// ছবি scan করে profile field key অনুযায়ী তথ্য ফেরত দেয়।
  /// কিছু না পেলে খালি map।
  static Future<Map<String, String>> scanImage(String path) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result =
          await recognizer.processImage(InputImage.fromFilePath(path));
      return parseNidText(result.text);
    } finally {
      await recognizer.close();
    }
  }

  static const _bnDigits = {
    '০': '0', '১': '1', '২': '2', '৩': '3', '৪': '4',
    '৫': '5', '৬': '6', '৭': '7', '৮': '8', '৯': '9',
  };

  static String _normalizeDigits(String s) {
    var out = s;
    _bnDigits.forEach((k, v) => out = out.replaceAll(k, v));
    return out;
  }

  /// OCR লেখা থেকে NID-এর তথ্য বের করা। আলাদা করে test করা যায়।
  static Map<String, String> parseNidText(String raw) {
    final out = <String, String>{};
    final text = _normalizeDigits(raw);
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    // --- NID নম্বর: 10 (স্মার্ট কার্ড), 13 বা 17 অঙ্ক ---
    String? nid;
    // আগে লেবেলের পাশের নম্বর খুঁজি (ID NO / NID / জাতীয় পরিচয় নং)।
    final labelled = RegExp(
      r'(?:ID\s*NO|NID|জাতীয়\s*পরিচয়\s*নং|পরিচয়\s*নং)\s*[:\-]?\s*([0-9][0-9\s\-]{8,20}[0-9])',
      caseSensitive: false,
    ).firstMatch(text);
    if (labelled != null) {
      nid = _validNid(labelled.group(1)!);
    }
    if (nid == null) {
      // লেবেল না পেলে সব অঙ্কের দল থেকে মানানসই দৈর্ঘ্যেরটা নিই,
      // জন্মতারিখের সাল/তারিখ যাতে ধরা না পড়ে সেজন্য 10+ অঙ্কই শুধু।
      for (final m in RegExp(r'[0-9][0-9\s\-]{8,20}[0-9]').allMatches(text)) {
        nid = _validNid(m.group(0)!);
        if (nid != null) break;
      }
    }
    if (nid != null) out['nid'] = nid;

    // --- জন্মতারিখ ---
    final dob = _parseDob(text);
    if (dob != null) out['dob'] = dob;

    // --- ইংরেজি নাম: "Name" লেবেলের পরের/একই লাইনের লেখা ---
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final m = RegExp(r'^Name\s*[:\-]?\s*(.*)$', caseSensitive: false)
          .firstMatch(line);
      if (m == null) continue;
      var candidate = m.group(1)!.trim();
      if (candidate.isEmpty && i + 1 < lines.length) {
        candidate = lines[i + 1].trim();
      }
      final cleaned = _cleanEnglishName(candidate);
      if (cleaned != null) {
        out['nameEn'] = cleaned;
        break;
      }
    }
    // লেবেল না পেলে: সবচেয়ে লম্বা বড় হাতের ইংরেজি লাইন (কার্ডের
    // শিরোনামের লেখা বাদ দিয়ে)।
    if (!out.containsKey('nameEn')) {
      String? best;
      for (final line in lines) {
        // কার্ডে নাম বড় হাতের অক্ষরে থাকে — সাধারণ লেখাকে নাম ভাববো না।
        final letters = line.replaceAll(RegExp(r'[^A-Za-z]'), '');
        if (letters.isEmpty) continue;
        final upperCount =
            letters.split('').where((c) => c == c.toUpperCase()).length;
        if (upperCount / letters.length < 0.8) continue;
        final cleaned = _cleanEnglishName(line);
        if (cleaned == null) continue;
        if (best == null || cleaned.length > best.length) best = cleaned;
      }
      if (best != null) out['nameEn'] = best;
    }

    // --- বাংলা নাম/পিতা/মাতা (OCR বাংলা পড়তে পারলে) ---
    _banglaField(lines, ['নাম'], 'nameBn', out);
    _banglaField(lines, ['পিতা'], 'fatherBn', out);
    _banglaField(lines, ['মাতা'], 'motherBn', out);

    return out;
  }

  static String? _validNid(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length == 10 || digits.length == 13 || digits.length == 17) {
      return digits;
    }
    return null;
  }

  static String? _parseDob(String text) {
    const months = {
      'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
      'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
    };
    // 05 Jan 1990 / 5 January 1990
    var m = RegExp(r'(\d{1,2})\s+([A-Za-z]{3,9})\s+(\d{4})').firstMatch(text);
    if (m != null) {
      final month = months[m.group(2)!.toLowerCase().substring(0, 3)];
      if (month != null) {
        return _ymd(int.parse(m.group(3)!), month, int.parse(m.group(1)!));
      }
    }
    // 05/01/1990 বা 05-01-1990 (দিন/মাস/সাল)
    m = RegExp(r'(\d{1,2})[/\-](\d{1,2})[/\-](\d{4})').firstMatch(text);
    if (m != null) {
      return _ymd(
          int.parse(m.group(3)!), int.parse(m.group(2)!), int.parse(m.group(1)!));
    }
    // 1990-01-05
    m = RegExp(r'(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(text);
    if (m != null) {
      return _ymd(
          int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
    }
    return null;
  }

  static String? _ymd(int year, int month, int day) {
    if (year < 1900 || year > DateTime.now().year) return null;
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final d = DateTime(year, month, day);
    if (d.year != year || d.month != month || d.day != day) return null;
    final mm = month.toString().padLeft(2, '0');
    final dd = day.toString().padLeft(2, '0');
    return '$year-$mm-$dd';
  }

  static const _notName = [
    'GOVERNMENT', 'BANGLADESH', 'NATIONAL', 'IDENTITY', 'CARD',
    'PEOPLES', 'REPUBLIC', 'DATE', 'BIRTH', 'BLOOD', 'GROUP',
    'SIGNATURE', 'ADDRESS', 'VILLAGE', 'DISTRICT', 'UPAZILA',
  ];

  static String? _cleanEnglishName(String raw) {
    var s = raw.replaceAll(RegExp(r'[^A-Za-z.\s]'), ' ').trim();
    s = s.replaceAll(RegExp(r'\s+'), ' ');
    if (s.length < 3) return null;
    final upper = s.toUpperCase();
    for (final bad in _notName) {
      if (upper.contains(bad)) return null;
    }
    // নাম সাধারণত বড় হাতের অক্ষরে থাকে; অন্তত দুটি শব্দ বা লম্বা এক শব্দ।
    final words = s.split(' ');
    if (words.length < 2 && s.length < 6) return null;
    // Title Case করে দিই: MD. HANIF SARDER -> Md. Hanif Sarder
    return words
        .map((w) => w.isEmpty
            ? w
            : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
  }

  static void _banglaField(List<String> lines, List<String> labels,
      String key, Map<String, String> out) {
    if (out.containsKey(key)) return;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      for (final label in labels) {
        if (!line.startsWith(label)) continue;
        var rest = line.substring(label.length).trim();
        rest = rest.replaceFirst(RegExp(r'^[:\-]\s*'), '');
        if (rest.isEmpty && i + 1 < lines.length) rest = lines[i + 1].trim();
        // বাংলা হরফ থাকলেই নিই, লেবেলের লেখা নিজে নয়।
        if (RegExp(r'[ঀ-৿]').hasMatch(rest) &&
            !labels.any((l) => rest.startsWith(l))) {
          out[key] = rest;
          return;
        }
      }
    }
  }
}
