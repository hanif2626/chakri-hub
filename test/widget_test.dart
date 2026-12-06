import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:chakrihub/main.dart';
import 'package:chakrihub/models/models.dart';
import 'package:chakrihub/services/teletalk_service.dart';
import 'package:chakrihub/services/update_service.dart';

void main() {
  testWidgets('app starts and shows title', (tester) async {
    SharedPreferences.setMockInitialValues({'setup_done_v1': true});
    await tester.pumpWidget(const ChakriHubApp());
    // নেটওয়ার্ক টাইমআউট/রিট্রাই টাইমারগুলো শেষ হতে দিই (টেস্টে HTTP 400 ফেরত আসে)
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(seconds: 30));
    }
    expect(find.text('চাকুরি Hub'), findsWidgets);
  });

  test('profile json round trip keeps values and targets', () {
    final p = ApplicantProfile(
      id: 'x',
      isDefault: true,
      target1: 'কম্পিউটার অপারেটর',
      values: {'nameEn': 'Test Name', 'permanentDistrict': 'Joypurhat'},
    );
    final back = ApplicantProfile.fromJson(p.toJson());
    expect(back.get('nameEn'), 'Test Name');
    expect(back.isDefault, true);
    expect(back.targets, ['কম্পিউটার অপারেটর']);
  });

  test('missing labels lists empty required fields by name only', () {
    final p = ApplicantProfile(id: 'x');
    final missing = p.missingTeletalkLabels();
    expect(missing, contains('নাম (ইংরেজি)'));
    expect(missing, contains('স্থায়ী ঠিকানা — জেলা'));
  });

  test('version compare', () {
    expect(UpdateService.isNewer('1.0.1', '1.0.0'), true);
    expect(UpdateService.isNewer('1.0.0', '1.0.0'), false);
    expect(UpdateService.isNewer('0.9.9', '1.0.0'), false);
  });

  test('personalized matching uses target keywords', () {
    final profile = ApplicantProfile(
      id: 'x',
      target1: 'অফিস সহায়ক',
      values: {'permanentDistrict': 'Joypurhat'},
    );
    final circular = Circular(
      id: 'c1',
      orgName: 'Food Directorate',
      orgNameBn: 'খাদ্য অধিদপ্তর',
      designations: const [
        Designation(
          id: 'd1',
          titleBn: 'অফিস সহায়ক',
          titleEn: 'Office Support Staff',
          applyUrl: '',
          detailsUrl: '',
        ),
        Designation(
          id: 'd2',
          titleBn: 'গাড়ি চালক',
          titleEn: 'Driver',
          applyUrl: '',
          detailsUrl: '',
        ),
      ],
    );
    final matched = TeletalkService.personalized([circular], profile);
    expect(matched.length, 1);
    expect(matched.first.designations.map((d) => d.id), ['d1']);
  });
}
