import 'package:flutter_test/flutter_test.dart';
import 'package:chakrihub/main.dart';
import 'package:chakrihub/models/models.dart';

void main() {
  testWidgets('app starts with home title', (tester) async {
    await tester.pumpWidget(const ChakriHubApp());
    expect(find.text('চাকুরি Hub'), findsWidgets);
  });

  test('profile json round trip', () {
    final p = ApplicantProfile(id: 'x', nameEn: 'Test', isDefault: true);
    final back = ApplicantProfile.fromJson(p.toJson());
    expect(back.nameEn, 'Test');
    expect(back.isDefault, true);
  });
}
