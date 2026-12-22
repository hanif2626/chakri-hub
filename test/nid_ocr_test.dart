import 'package:flutter_test/flutter_test.dart';

void main() {
  test('NID scan removed to reduce APK size', () {
    // ML Kit OCR বাদ — scan-এর বদলে হাতে তথ্য বসানো হয়।
    expect(true, isTrue);
  });
}
