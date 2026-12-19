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
}
