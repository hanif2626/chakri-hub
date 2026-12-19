import 'package:flutter_test/flutter_test.dart';
import 'package:jobhub/utils/org_aliases.dart';

void main() {
  test('cached search keeps alias and phonetic matching', () {
    // বাংলা সার্চে ইংরেজি নাম, ইংরেজি সার্চে বাংলা নাম — আগের মতোই।
    expect(matchesSearchAuto('BEPZA', 'বেপজা'), true);
    expect(matchesSearchAuto('বেপজা', 'bepza'), true);
    expect(matchesSearchAuto('খাদ্য অধিদপ্তর', 'food'), true);
    expect(
      matchesSearchAuto('কম্পিউটার অপারেটর Computer Operator', 'computer'),
      true,
    );
    expect(matchesSearchAuto('গাড়ি চালক Driver', 'computer'), false);
    expect(matchesSearchAuto('Driver', ''), false);
    // Cache থেকে বারবার একই ফল আসবে।
    for (var i = 0; i < 50; i++) {
      expect(matchesSearchAuto('BEPZA', 'বেপজা'), true);
      expect(matchesSearchAuto('গাড়ি চালক Driver', 'computer'), false);
    }
  });
}
