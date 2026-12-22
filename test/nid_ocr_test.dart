import 'package:flutter_test/flutter_test.dart';
import 'package:jobhub/services/nid_ocr_service.dart';

void main() {
  test('smart card OCR: name, dob, 10-digit nid', () {
    final r = NidOcrService.parseNidText('''
Government of the Peoples Republic of Bangladesh
National Identity Card
Name
MD. HANIF SARDER
Date of Birth
05 Jan 1990
ID NO: 1234567890
''');
    expect(r['nameEn'], 'Md. Hanif Sarder');
    expect(r['dob'], '1990-01-05');
    expect(r['nid'], '1234567890');
  });

  test('old card: 17-digit nid with spaces, dd/mm/yyyy dob', () {
    final r = NidOcrService.parseNidText('''
Name: RAHIM UDDIN
Date of Birth: 12/03/1985
ID NO 1985 123 4567 890123
''');
    expect(r['nameEn'], 'Rahim Uddin');
    expect(r['dob'], '1985-03-12');
    expect(r['nid'], '19851234567890123');
  });

  test('bangla labels and digits parse when OCR returns them', () {
    final r = NidOcrService.parseNidText('''
নাম: হানিফ সরদার
পিতা: আব্দুল করিম
মাতা: ফাতেমা বেগম
জাতীয় পরিচয় নং: ১২৩৪৫৬৭৮৯০
''');
    expect(r['nameBn'], 'হানিফ সরদার');
    expect(r['fatherBn'], 'আব্দুল করিম');
    expect(r['motherBn'], 'ফাতেমা বেগম');
    expect(r['nid'], '1234567890');
  });

  test('garbage text yields nothing, no crash', () {
    expect(NidOcrService.parseNidText(''), isEmpty);
    expect(NidOcrService.parseNidText('hello world 123'), isEmpty);
  });

  test('invalid date rejected', () {
    final r = NidOcrService.parseNidText('Date of Birth 31 Feb 1990');
    expect(r.containsKey('dob'), isFalse);
  });
}
