import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jobhub/main.dart';
import 'package:jobhub/models/models.dart';
import 'package:jobhub/services/circular_check_service.dart';
import 'package:jobhub/services/notification_service.dart';
import 'package:jobhub/services/profile_store.dart';
import 'package:jobhub/services/teletalk_service.dart';
import 'package:jobhub/services/update_service.dart';
import 'package:jobhub/services/filler_script.dart';
import 'package:jobhub/services/pdf_share.dart';
import 'package:jobhub/widgets/web_error_view.dart';

void main() {
  testWidgets('app starts and shows title', (tester) async {
    SharedPreferences.setMockInitialValues(
        {'setup_done_v1': true, 'policy_accepted_version_v1': 1, 'auto_backup_prompt_shown_v1': true});
    await tester.pumpWidget(const JobHubApp());
    // নেটওয়ার্ক টাইমআউট/রিট্রাই টাইমারগুলো শেষ হতে দিই (টেস্টে HTTP 400 ফেরত আসে)
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(seconds: 30));
    }
    expect(find.text('আপনার জন্য'), findsWidgets);
  });

  test('web error reason is Bengali, never blank', () {
    expect(webErrorReason(null), contains('সাইট'));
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

  test('only exact owner name+phone profile is ad-free', () {
    ApplicantProfile named(String nameEn,
            {String nameBn = '', String mobile = ''}) =>
        ApplicantProfile(
          id: 'x',
          values: {'nameEn': nameEn, 'nameBn': nameBn, 'mobile': mobile},
        );
    const ownerPhone = '01788196143';
    // নাম + নম্বর দুটোই মিললে বন্ধ।
    expect(named('Hanif Sarder', mobile: ownerPhone).isAdFreeOwnerProfile,
        true);
    expect(
        named('HANIF SARDER', mobile: '+8801788196143').isAdFreeOwnerProfile,
        true);
    expect(
        named('', nameBn: 'হানিফ সরদার', mobile: ownerPhone)
            .isAdFreeOwnerProfile,
        true);
    // অন্য Hanif / অন্য নম্বর — বিজ্ঞাপন চলবে।
    expect(named('Hanif Sarder').isAdFreeOwnerProfile, false);
    expect(named('Hanif Sarder', mobile: '01700000000').isAdFreeOwnerProfile,
        false);
    expect(named('Hanif Uddin', mobile: ownerPhone).isAdFreeOwnerProfile,
        false);
    expect(named('MD. HANIF SARDER', mobile: ownerPhone).isAdFreeOwnerProfile,
        false);
    expect(named('Rahim Uddin', mobile: ownerPhone).isAdFreeOwnerProfile,
        false);
    expect(named('').isAdFreeOwnerProfile, false);
  });

  test('missing labels lists empty required fields by name only', () {
    final p = ApplicantProfile(id: 'x');
    final missing = p.missingTeletalkLabels();
    expect(missing, contains('নাম (ইংরেজি)'));
    expect(missing, contains('স্থায়ী ঠিকানা — জেলা'));
  });

  test('github build keeps self-update (amazon flag off by default)', () {
    // CI-র amazon flavor build-এ --dart-define=AMAZON_BUILD=true দিলে
    // checkForUpdate সবসময় null ফেরত দেয়; সাধারণ build/test-এ বন্ধ নয়।
    expect(amazonBuild, false);
  });

  test('update check strips split-abi versionCode offset', () {
    // arm64 split APK: versionCode = 2000 + release নম্বর।
    // এই offset বাদ না দিলে 2099 > tag 107 হয়ে আপডেট পেজ
    // কখনোই আসত না — আসল bug এটাই ছিল।
    expect(UpdateService.normalizeVersionCode(2099), 99);
    expect(UpdateService.normalizeVersionCode(2108), 108);
    expect(UpdateService.normalizeVersionCode(108), 108);
    expect(UpdateService.normalizeVersionCode(0), 0);
    expect(UpdateService.currentRelease(2000 + appRelease), appRelease);
    expect(UpdateService.currentRelease(0), appRelease);
  });

  test('update picks github apk, never amazon flavor', () {
    // API তালিকায় amazon asset আগে আসে; ওটা ইনস্টল হলে
    // self-update বন্ধ হয়ে আপডেট পেজ আর আসবে না।
    expect(
      UpdateService.pickApkAssetName([
        'ChakriHub-amazon-arm64.apk',
        'ChakriHub-arm64.apk',
      ]),
      'ChakriHub-arm64.apk',
    );
    expect(
      UpdateService.pickApkAssetName(['ChakriHub-amazon-arm64.apk']),
      isNull,
    );
  });

  test('pdf share sends file name and app link text', () {
    // শেয়ারে আসল PDF ফাইলের সাথে অ্যাপের ডাউনলোড লিংকও যাবে।
    expect(pdfShareText('ডাক বিভাগ সার্কুলার'),
        contains('https://github.com/hanif2626/chakri-hub/releases/latest'));
    expect(pdfShareText('ডাক বিভাগ সার্কুলার'), contains('ডাক বিভাগ সার্কুলার'));
    expect(pdfShareFileName('ডাক বিভাগ: পোস্টম্যান/মেইল গার্ড'),
        'ডাক বিভাগ পোস্টম্যান মেইল গার্ড.pdf');
    expect(pdfShareFileName('  '), 'Job Hub PDF.pdf');
    expect(pdfShareFileName('notice.PDF'), 'notice.PDF');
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

  Circular makeCircular(String id, List<Designation> designations) => Circular(
    id: id,
    orgName: 'Org $id',
    orgNameBn: 'প্রতিষ্ঠান $id',
    designations: designations,
  );

  Designation makeDesignation(String id, String titleBn) => Designation(
    id: id,
    titleBn: titleBn,
    titleEn: '',
    applyUrl: '',
    detailsUrl: '',
  );

  test(
    'new circular detection flags every unseen designation',
    () {
      final profile = ApplicantProfile(id: 'x', target1: 'অফিস সহায়ক');
      final all = [
        makeCircular('c1', [
          makeDesignation('d1', 'অফিস সহায়ক'),
          makeDesignation('d2', 'অফিস সহায়ক'),
          makeDesignation('d3', 'গাড়ি চালক'),
        ]),
        makeCircular('c2', [makeDesignation('d4', 'গাড়ি চালক')]),
      ];
      // d1 আগেই দেখা — বাকি সবই নতুন, লক্ষ্যের সাথে মিলুক বা না মিলুক।
      final hits = CircularCheckService.detectNew(all, profile, {'d1'});
      expect(hits.length, 2);
      expect(hits.first.circular.id, 'c1');
      expect(hits.first.newDesignations.map((d) => d.id), ['d2', 'd3']);
      // সব দেখা থাকলে কিছুই নতুন নয়।
      expect(
        CircularCheckService.detectNew(all, profile, {'d1', 'd2', 'd3', 'd4'}),
        isEmpty,
      );
      // লক্ষ্য না থাকলেও নতুন সার্কুলারের নোটিফিকেশন আসবে।
      final noTarget = ApplicantProfile(id: 'y');
      expect(CircularCheckService.detectNew(all, noTarget, {}).length, 2);
    },
  );

  test(
    'seen designation store round trip and notification toggle default',
    () async {
      SharedPreferences.setMockInitialValues({});
      final store = ProfileStore();
      expect(await store.isSeenInitialized(), false);
      expect(await store.circularNotificationsEnabled(), true);
      await store.saveSeenDesignationIds({'d1', 'd2'});
      await store.setSeenInitialized();
      expect(await store.loadSeenDesignationIds(), {'d1', 'd2'});
      expect(await store.isSeenInitialized(), true);
      await store.setCircularNotificationsEnabled(false);
      expect(await store.circularNotificationsEnabled(), false);
    },
  );

  test('notification id is stable per circular', () {
    expect(
      NotificationService.stableId('org-1|Food'),
      NotificationService.stableId('org-1|Food'),
    );
    expect(
      NotificationService.stableId('org-1|Food'),
      isNot(NotificationService.stableId('org-2|Food')),
    );
  });

  test('DC office and tax zone filtered by permanent district', () {
    final profile = ApplicantProfile(
      id: 'x',
      target1: 'অফিস সহায়ক',
      values: {'permanentDistrict': 'Joypurhat'},
    );
    Circular org(String id, String name) => Circular(
          id: id,
          orgName: name,
          orgNameBn: '',
          designations: const [
            Designation(
              id: 'd',
              titleBn: 'অফিস সহায়ক',
              titleEn: 'Office Support Staff',
              vacancy: 5,
              applyUrl: '',
              detailsUrl: '',
            ),
          ],
        );
    final dcChandpur = org('c1', 'DC Office Chandpur ( DCCHANDPUR )');
    final dcJoypurhat = org('c2', 'DC Office Joypurhat');
    final taxBogra = org('c3', 'Tax Zone- Bogra (TAXBOG)');
    final taxRajshahi = org('c4', 'Tax Zone- Rajshahi');
    expect(TeletalkService.eligibleDistricts(dcChandpur), ['Chandpur']);
    expect(TeletalkService.districtEligible(dcChandpur, profile), false);
    expect(TeletalkService.districtEligible(dcJoypurhat, profile), true);
    // বগুড়া ট্যাক্স জোনে জয়পুরহাট যোগ্য, রাজশাহী জোনে নয়।
    expect(TeletalkService.districtEligible(taxBogra, profile), true);
    expect(TeletalkService.districtEligible(taxRajshahi, profile), false);
    final matched = TeletalkService.personalized(
        [dcChandpur, dcJoypurhat, taxBogra, taxRajshahi], profile);
    expect(matched.map((c) => c.id), ['c2', 'c3']);
  });

  test('divisional commissioner filtered by own division', () {
    final profile = ApplicantProfile(
      id: 'x',
      target1: 'অফিস সহায়ক',
      values: {'permanentDistrict': 'Joypurhat'},
    );
    Circular org(String id, String name, String nameBn) => Circular(
          id: id,
          orgName: name,
          orgNameBn: nameBn,
          designations: const [
            Designation(
              id: 'd',
              titleBn: 'অফিস সহায়ক',
              titleEn: 'Office Support Staff',
              vacancy: 5,
              applyUrl: '',
              detailsUrl: '',
            ),
          ],
        );
    // জয়পুরহাট রাজশাহী বিভাগে — রাজশাহীরটা মিলবে, খুলনারটা নয়।
    final rajshahi = org('c1', 'Divisional Commissioner, Rajshahi', '');
    final khulna = org('c2', '', 'বিভাগীয় কমিশনারের কার্যালয়, খুলনা');
    expect(TeletalkService.districtEligible(rajshahi, profile), true);
    expect(TeletalkService.districtEligible(khulna, profile), false);
    expect(TeletalkService.eligibleDistricts(rajshahi),
        containsAll(['Rajshahi', 'Joypurhat', 'Bogura']));
  });

  test('other-district local circulars rank last, national/own do not', () {
    final profile = ApplicantProfile(
      id: 'x',
      target1: 'অফিস সহায়ক',
      values: {'permanentDistrict': 'Joypurhat'},
    );
    Circular org(String id, String name, [String nameBn = '']) => Circular(
          id: id,
          orgName: name,
          orgNameBn: nameBn,
          designations: const [
            Designation(
              id: 'd',
              titleBn: 'অফিস সহায়ক',
              titleEn: 'Office Support Staff',
              vacancy: 5,
              applyUrl: '',
              detailsUrl: '',
            ),
          ],
        );
    // অন্য জেলার স্থানীয় অফিস — শেষে যাবে।
    expect(
        TeletalkService.isOtherDistrictLocal(
            org('a', 'Civil Surgeon Office, Sylhet (CSSYLHET)'), profile),
        true);
    expect(
        TeletalkService.isOtherDistrictLocal(
            org('b', '', 'কাস্টমস, এক্সাইজ ও ভ্যাট কমিশনারেট, সিলেট'), profile),
        true);
    // নিজের জেলা — নয়।
    expect(
        TeletalkService.isOtherDistrictLocal(
            org('c', 'Civil Surgeon Office, Joypurhat'), profile),
        false);
    // সারা দেশের প্রতিষ্ঠান — নয় (নামে জেলা নেই / জাতীয়)।
    expect(
        TeletalkService.isOtherDistrictLocal(
            org('d', 'Bangladesh Bureau of Statistics (BBS)'), profile),
        false);
    expect(
        TeletalkService.isOtherDistrictLocal(
            org('e', 'Ministry of Social Welfare, Dhaka'), profile),
        false);
    expect(
        TeletalkService.isOtherDistrictLocal(
            org('f', 'University of Dhaka'), profile),
        false);
    // বগুড়া ট্যাক্স জোনে জয়পুরহাট যোগ্য — নিজেরই ধরা হবে।
    expect(
        TeletalkService.isOtherDistrictLocal(
            org('g', 'Tax Zone- Bogra (TAXBOG)'), profile),
        false);
    // প্রোফাইলে জেলা না থাকলে আগের আচরণ।
    final noDistrict = ApplicantProfile(id: 'y', target1: 'অফিস সহায়ক');
    expect(
        TeletalkService.isOtherDistrictLocal(
            org('h', 'Civil Surgeon Office, Sylhet'), noDistrict),
        false);
  });

  test('profiles keep separate data, photo and signature', () {
    final first = ApplicantProfile(
      id: 'p1',
      isDefault: true,
      photoPath: '/tmp/first.jpg',
      signaturePath: '/tmp/first-sign.jpg',
      values: {'nameEn': 'First Person'},
    );
    final second = ApplicantProfile(id: 'p2', profileName: 'প্রোফাইল ২');
    second.set('nameEn', 'Second Person');
    second.photoPath = '/tmp/second.jpg';
    second.signaturePath = '/tmp/second-sign.jpg';

    // নতুন প্রোফাইলে বদলালে আগেরটা বদলাবে না।
    expect(first.get('nameEn'), 'First Person');
    expect(first.photoPath, '/tmp/first.jpg');
    expect(first.signaturePath, '/tmp/first-sign.jpg');

    final backFirst = ApplicantProfile.fromJson(first.toJson());
    final backSecond = ApplicantProfile.fromJson(second.toJson());
    expect(backFirst.photoPath, '/tmp/first.jpg');
    expect(backSecond.photoPath, '/tmp/second.jpg');
    expect(backSecond.signaturePath, '/tmp/second-sign.jpg');
    expect(backSecond.get('nameEn'), 'Second Person');
  });

  test('legacy profile json without photo paths loads empty', () {
    final p = ApplicantProfile.fromJson({
      'id': 'p1',
      'profileName': 'আমার প্রোফাইল',
      'isDefault': true,
      'values': {'nameEn': 'Legacy'},
    });
    expect(p.photoPath, '');
    expect(p.signaturePath, '');
    expect(p.get('nameEn'), 'Legacy');
  });

  test('graduation/masters if-applicable auto mark script', () {
    // প্রোফাইলে স্নাতক/মাস্টার্স তথ্য থাকলে filler-এ Yes যাবে এবং
    // checkbox-টাই খোঁজা হবে (section-এর select ঘর নয় — ওটাই ছিল
    // mark না হওয়ার কারণ)।
    final p = ApplicantProfile(
      id: 'x',
      values: {'gradExam': 'Honors', 'mastersExam': 'M.A'},
    );
    final script = buildFillerScript(p);
    expect(script, contains('"gradApplicable":"Yes"'));
    expect(script, contains('"mastersApplicable":"Yes"'));
    expect(script, contains("key:'gradApplicable', checkboxOnly:true"));
    expect(script, contains("key:'mastersApplicable', checkboxOnly:true"));
    expect(script, contains('function applicableBox(level)'));
    // তথ্য না থাকলে mark করার নির্দেশ যাবে না।
    final empty = buildFillerScript(ApplicantProfile(id: 'y', values: {}));
    expect(empty, isNot(contains('"gradApplicable":"Yes"')));
    expect(empty, isNot(contains('"mastersApplicable":"Yes"')));
  });

  test('document keeps its profile id', () {
    const doc = DocumentEntry(
      id: 'd1',
      type: 'ছবি (Photo)',
      name: 'a.jpg',
      path: '/tmp/a.jpg',
      profileId: 'p2',
    );
    expect(DocumentEntry.fromJson(doc.toJson()).profileId, 'p2');
  });
}
