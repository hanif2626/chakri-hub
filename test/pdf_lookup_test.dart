import 'package:flutter_test/flutter_test.dart';
import 'package:jobhub/services/teletalk_service.dart';

void main() {
  test('advertisementCandidates: duplicate ঠিকানা একবারই, ক্রম ঠিক', () {
    final c = TeletalkService.advertisementCandidates('circular/a.pdf');
    expect(c.first,
        'https://alljobs.teletalk.com.bd/media/circular/a.pdf');
    expect(c.toSet().length, c.length);
    // p == noPublic হলে media ঠিকানা দুবার আসবে না
    expect(
        c.where((u) => u.endsWith('/media/circular/a.pdf')).length, 1);
  });

  test('advertisementCandidates: public/ উপসর্গ সামলায়', () {
    final c =
        TeletalkService.advertisementCandidates('/public/circular/a.pdf');
    expect(c.first,
        'https://alljobs.teletalk.com.bd/media/public/circular/a.pdf');
    expect(c, contains('https://alljobs.teletalk.com.bd/media/circular/a.pdf'));
    expect(c.toSet().length, c.length);
  });

  test('majorityAdvertisementUrl: প্রথম পদের ভুল file বাদ, সংখ্যাগরিষ্ঠটাই আসল', () {
    // Tax Zone-8 ঘটনা: প্রথম পদে অন্য প্রতিষ্ঠানের PDF (আলাদা size),
    // বাকি পদে আসলটা (নাম আলাদা, size এক)।
    final url = TeletalkService.majorityAdvertisementUrl([
      (url: 'https://x/army.pdf', size: 4513867),
      (url: 'https://x/tax-a.pdf', size: 2718015),
      (url: 'https://x/tax-b.pdf', size: 2718015),
      (url: 'https://x/tax-c.pdf', size: 2718015),
      null,
    ]);
    expect(url, 'https://x/tax-a.pdf');
  });

  test('majorityAdvertisementUrl: সমান হলে প্রথমটাই, খালি হলে null', () {
    expect(
        TeletalkService.majorityAdvertisementUrl([
          (url: 'https://x/a.pdf', size: 100),
          (url: 'https://x/b.pdf', size: 200),
        ]),
        'https://x/a.pdf');
    expect(TeletalkService.majorityAdvertisementUrl([null, null]), isNull);
    expect(
        TeletalkService.majorityAdvertisementUrl([
          (url: 'https://x/a.pdf', size: null),
          (url: 'https://x/a.pdf', size: null),
          (url: 'https://x/b.pdf', size: null),
        ]),
        'https://x/a.pdf');
  });
}
