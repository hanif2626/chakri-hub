import 'dart:convert';

/// Teletalk আবেদন ফর্মের একটি ঘর।
class ProfileField {
  final String key;
  final String label;
  final String hint;
  const ProfileField(this.key, this.label, this.hint);
}

/// আবেদন প্রোফাইল — My Manager-এর ApplicantProfile থেকে নেওয়া Teletalk
/// ঘর ও অপশন, Job Hub-এর নিজের মডেল হিসেবে। মানগুলো map-এ থাকে।
class ApplicantProfile {
  String id;
  String profileName;
  bool isDefault;
  String target1;
  String target2;
  // ছবি/স্বাক্ষর প্রতিটা প্রোফাইলের নিজের — আগে global ডকুমেন্ট
  // তালিকার সর্বশেষ ছবি সব প্রোফাইলে দেখাত, তাই নতুন প্রোফাইলে
  // ছবি বদলালে আগের প্রোফাইলের ছবিও বদলে যেত।
  String photoPath;
  String signaturePath;
  final Map<String, String> values;

  ApplicantProfile({
    required this.id,
    this.profileName = 'আমার প্রোফাইল',
    this.isDefault = false,
    this.target1 = '',
    this.target2 = '',
    this.photoPath = '',
    this.signaturePath = '',
    Map<String, String>? values,
  }) : values = values ?? {};

  String get(String key) => values[key]?.trim() ?? '';
  bool has(String key) => get(key).isNotEmpty;
  void set(String key, String value) => values[key] = value.trim();

  List<String> get targets =>
      [target1, target2].where((t) => t.trim().isNotEmpty).toList();

  /// মালিকের (Hanif Sarder) প্রোফাইল কিনা — এই প্রোফাইল থাকলে
  /// কোনো বিজ্ঞাপন দেখানো/লোড করা হবে না (নিজের বিজ্ঞাপনে
  /// ভুল করে ক্লিক পড়ার ঝুঁকি এড়াতে)। নাম ইংরেজি/বাংলা,
  /// প্রোফাইলের নাম, Md./Mohammad উপসর্গসহ মিলিয়ে দেখা হয়।
  bool get isAdFreeOwnerProfile {
    // শুধু মালিকের নিজের প্রোফাইলেই বিজ্ঞাপন বন্ধ: নাম হুবহু
    // "Hanif Sarder" (বা বাংলায় "হানিফ সরদার") এবং মোবাইল নম্বর
    // হুবহু মালিকের নম্বর — দুটোই মিলতে হবে (মালিকের নির্দেশ
    // 2026-12-18)। অন্য কোনো Hanif নামের ব্যবহারকারীর জন্য
    // বিজ্ঞাপন স্বাভাবিকভাবে চলবে।
    var phone = get('mobile').replaceAll(RegExp(r'\D'), '');
    if (phone.startsWith('880')) phone = '0${phone.substring(3)}';
    if (phone != '01788196143') return false;
    for (final raw in [get('nameEn'), profileName]) {
      if (normalizeOption(raw) == 'hanif sarder') return true;
    }
    for (final raw in [get('nameBn'), profileName]) {
      if (raw.trim() == 'হানিফ সরদার') return true;
    }
    return false;
  }

  static const hasKeys = ['nidHas', 'birthRegHas', 'passportHas'];
  static const _gradKeys = [
    'gradExam', 'gradUniversity', 'gradSubject', 'gradYear',
    'gradResultType', 'gradResult', 'gradDuration',
  ];
  static const _mastersKeys = [
    'mastersExam', 'mastersUniversity', 'mastersSubject', 'mastersYear',
    'mastersResultType', 'mastersResult', 'mastersDuration',
  ];

  String valueForAutofill(String key) {
    switch (key) {
      case 'nidHas':
        return has('nid') ? 'Yes' : get('nidHas');
      case 'birthRegHas':
        if (has('birthReg')) return 'Yes';
        final v = get('birthRegHas');
        return v.isNotEmpty ? v : (has('nid') ? 'No' : '');
      case 'passportHas':
        if (has('passportNo')) return 'Yes';
        final v = get('passportHas');
        return v.isNotEmpty ? v : (has('nid') ? 'No' : '');
      case 'confirmMobile':
        return get('mobile');
      case 'gradApplicable':
        return _gradKeys.any(has) ? 'Yes' : '';
      case 'mastersApplicable':
        return _mastersKeys.any(has) ? 'Yes' : '';
      case 'jscGroup':
      case 'sscGroup':
      case 'hscGroup':
        return canonicalGroup(get(key));
      default:
        return get(key);
    }
  }

  static String canonicalGroup(String raw) {
    final v = raw.trim();
    if (v.isEmpty) return '';
    const site = ['Business Studies', 'General', 'Humanities', 'Science', 'Other'];
    final n = normalizeOption(v);
    for (final s in site) {
      if (normalizeOption(s) == n) return s;
    }
    const synonyms = {
      'business': 'Business Studies',
      'commerce': 'Business Studies',
      'arts': 'Humanities',
      'agriculture': 'Other',
      'home economics': 'Other',
      'islamic studies': 'Other',
      'music': 'Other',
      'arts and crafts': 'Other',
    };
    return synonyms[n] ?? v;
  }

  static String normalizeOption(String s) {
    final noDots = s.toLowerCase().replaceAll(RegExp(r"[.`'’‘]"), '');
    return noDots
        .replaceAll(RegExp(r'[^a-z0-9\u0980-\u09FF]+'), ' ')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  /// Teletalk ফর্মে লাগবে এমন ঘর ফাঁকা থাকলে শুধু ঘরের নামের তালিকা।
  List<String> missingTeletalkLabels() {
    final out = <String>[];
    void need(String key) {
      if (!has(key)) out.add(labelOf(key));
    }

    for (final k in [
      'nameEn', 'nameBn', 'fatherEn', 'fatherBn', 'motherEn', 'motherBn',
      'dob', 'gender', 'religion', 'mobile', 'email', 'maritalStatus',
    ]) {
      need(k);
    }
    if (valueForAutofill('nidHas') == 'Yes') need('nid');
    if (!has('nid') && valueForAutofill('nidHas').isEmpty) out.add(labelOf('nid'));
    if (valueForAutofill('birthRegHas') == 'Yes') need('birthReg');
    if (valueForAutofill('passportHas') == 'Yes') need('passportNo');
    if (get('maritalStatus').toLowerCase() == 'married') need('spouseName');
    for (final k in [
      'presentVillage', 'presentDistrict', 'presentUpazila',
      'presentPostOffice', 'presentPostCode',
      'permanentVillage', 'permanentDistrict', 'permanentUpazila',
      'permanentPostOffice', 'permanentPostCode',
    ]) {
      need(k);
    }
    // JSC খুব rare — আংশিক ভরা থাকলেই বাকিগুলো মনে করিয়ে দেবে, আবশ্যিক নয়।
    const jscKeys = [
      'jscExam', 'jscGroup', 'jscRoll', 'jscReg', 'jscBoard', 'jscYear',
      'jscResultType', 'jscGpa',
    ];
    if (jscKeys.any(has)) {
      for (final k in ['jscExam', 'jscRoll', 'jscBoard', 'jscYear']) {
        need(k);
      }
    }
    for (final level in ['ssc', 'hsc']) {
      need('${level}Exam');
      need('${level}Roll');
      need('${level}Group');
      need('${level}Board');
      need('${level}ResultType');
      if (get('${level}ResultType').toUpperCase().contains('GPA')) {
        need('${level}Gpa');
      }
      need('${level}Year');
    }
    if (_gradKeys.any(has)) {
      for (final k in _gradKeys) {
        need(k);
      }
    }
    if (_mastersKeys.any(has)) {
      for (final k in _mastersKeys) {
        need(k);
      }
    }
    return out;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'profileName': profileName,
        'isDefault': isDefault,
        'target1': target1,
        'target2': target2,
        'photoPath': photoPath,
        'signaturePath': signaturePath,
        'values': values,
      };

  factory ApplicantProfile.fromJson(Map<String, dynamic> j) {
    final rawValues = j['values'];
    final values = <String, String>{};
    if (rawValues is Map) {
      rawValues.forEach((k, v) => values[k.toString()] = v?.toString() ?? '');
    } else {
      // পুরনো scaffold ফরম্যাট থেকে মাইগ্রেশন
      for (final f in fields) {
        final v = j[f.key];
        if (v != null) values[f.key] = v.toString();
      }
    }
    return ApplicantProfile(
      id: j['id']?.toString() ?? 'p1',
      profileName: j['profileName']?.toString() ?? 'প্রোফাইল',
      isDefault: j['isDefault'] as bool? ?? false,
      target1: j['target1']?.toString() ?? '',
      target2: j['target2']?.toString() ?? '',
      photoPath: j['photoPath']?.toString() ?? '',
      signaturePath: j['signaturePath']?.toString() ?? '',
      values: values,
    );
  }

  String encode() => jsonEncode(toJson());

  static const fields = <ProfileField>[
    ProfileField('nameEn', 'নাম (ইংরেজি)', "Applicant's Name"),
    ProfileField('nameBn', 'নাম (বাংলা)', ''),
    ProfileField('fatherEn', 'পিতার নাম (ইংরেজি)', ''),
    ProfileField('fatherBn', 'পিতার নাম (বাংলা)', ''),
    ProfileField('motherEn', 'মাতার নাম (ইংরেজি)', ''),
    ProfileField('motherBn', 'মাতার নাম (বাংলা)', ''),
    ProfileField('dob', 'জন্মতারিখ', 'yyyy-mm-dd'),
    ProfileField('nid', 'জাতীয় পরিচয়পত্র (NID) নম্বর', ''),
    ProfileField('birthReg', 'জন্মনিবন্ধন নম্বর', ''),
    ProfileField('passportNo', 'পাসপোর্ট নম্বর', ''),
    ProfileField('mobile', 'মোবাইল নম্বর', '01XXXXXXXXX'),
    ProfileField('email', 'ইমেইল', ''),
    ProfileField('gender', 'লিঙ্গ', 'Male / Female'),
    ProfileField('religion', 'ধর্ম', ''),
    ProfileField('nationality', 'জাতীয়তা', 'Bangladeshi'),
    ProfileField('maritalStatus', 'বৈবাহিক অবস্থা', 'Single / Married'),
    ProfileField('spouseName', 'স্বামী/স্ত্রীর নাম (বিবাহিত হলে)', ''),
    ProfileField('quota', 'কোটা (থাকলে)', ''),
    ProfileField('departmentalStatus', 'বিভাগীয় অবস্থা', ''),
    ProfileField('presentCareOf', 'বর্তমান ঠিকানা — প্রযত্নে (Care of)', ''),
    ProfileField('presentVillage', 'বর্তমান ঠিকানা — গ্রাম/রোড/বাসা', ''),
    ProfileField('presentPostOffice', 'বর্তমান ঠিকানা — ডাকঘর', ''),
    ProfileField('presentPostCode', 'বর্তমান ঠিকানা — পোস্ট কোড', ''),
    ProfileField('presentDistrict', 'বর্তমান ঠিকানা — জেলা', ''),
    ProfileField('presentUpazila', 'বর্তমান ঠিকানা — উপজেলা/থানা', ''),
    ProfileField('permanentCareOf', 'স্থায়ী ঠিকানা — প্রযত্নে (Care of)', ''),
    ProfileField('permanentVillage', 'স্থায়ী ঠিকানা — গ্রাম/রোড/বাসা', ''),
    ProfileField('permanentPostOffice', 'স্থায়ী ঠিকানা — ডাকঘর', ''),
    ProfileField('permanentPostCode', 'স্থায়ী ঠিকানা — পোস্ট কোড', ''),
    ProfileField('permanentDistrict', 'স্থায়ী ঠিকানা — জেলা', ''),
    ProfileField('permanentUpazila', 'স্থায়ী ঠিকানা — উপজেলা/থানা', ''),
    ProfileField('jscExam', 'JSC পরীক্ষার নাম', 'J.S.C / J.D.C'),
    ProfileField('jscGroup', 'JSC গ্রুপ/বিষয়', ''),
    ProfileField('jscRoll', 'JSC রোল', ''),
    ProfileField('jscReg', 'JSC রেজিস্ট্রেশন', ''),
    ProfileField('jscBoard', 'JSC বোর্ড', ''),
    ProfileField('jscYear', 'JSC পাসের সাল', ''),
    ProfileField('jscResultType', 'JSC ফলাফলের ধরন', ''),
    ProfileField('jscGpa', 'JSC GPA/ফলাফলের মান', ''),
    ProfileField('sscExam', 'SSC পরীক্ষার নাম', 'S.S.C / Dakhil'),
    ProfileField('sscGroup', 'SSC গ্রুপ/বিষয়', ''),
    ProfileField('sscRoll', 'SSC রোল', ''),
    ProfileField('sscReg', 'SSC রেজিস্ট্রেশন', ''),
    ProfileField('sscBoard', 'SSC বোর্ড', ''),
    ProfileField('sscYear', 'SSC পাসের সাল', ''),
    ProfileField('sscResultType', 'SSC ফলাফলের ধরন', ''),
    ProfileField('sscGpa', 'SSC GPA/ফলাফলের মান', ''),
    ProfileField('hscExam', 'HSC পরীক্ষার নাম', 'H.S.C / Alim'),
    ProfileField('hscGroup', 'HSC গ্রুপ/বিষয়', ''),
    ProfileField('hscRoll', 'HSC রোল', ''),
    ProfileField('hscReg', 'HSC রেজিস্ট্রেশন', ''),
    ProfileField('hscBoard', 'HSC বোর্ড', ''),
    ProfileField('hscYear', 'HSC পাসের সাল', ''),
    ProfileField('hscResultType', 'HSC ফলাফলের ধরন', ''),
    ProfileField('hscGpa', 'HSC GPA/ফলাফলের মান', ''),
    ProfileField('gradExam', 'স্নাতক পরীক্ষার নাম', ''),
    ProfileField('gradUniversity', 'স্নাতক বিশ্ববিদ্যালয়/প্রতিষ্ঠান', ''),
    ProfileField('gradSubject', 'স্নাতক বিষয়/ডিগ্রি', ''),
    ProfileField('gradYear', 'স্নাতক পাসের সাল', ''),
    ProfileField('gradResultType', 'স্নাতক ফলাফলের ধরন', ''),
    ProfileField('gradResult', 'স্নাতক ফলাফল (CGPA/বিভাগ)', ''),
    ProfileField('gradDuration', 'স্নাতক কোর্সের মেয়াদ', ''),
    ProfileField('mastersExam', 'মাস্টার্স পরীক্ষার নাম', ''),
    ProfileField('mastersUniversity', 'মাস্টার্স বিশ্ববিদ্যালয়/প্রতিষ্ঠান', ''),
    ProfileField('mastersSubject', 'মাস্টার্স বিষয়/ডিগ্রি', ''),
    ProfileField('mastersYear', 'মাস্টার্স পাসের সাল', ''),
    ProfileField('mastersResultType', 'মাস্টার্স ফলাফলের ধরন', ''),
    ProfileField('mastersResult', 'মাস্টার্স ফলাফল (CGPA/বিভাগ)', ''),
    ProfileField('mastersDuration', 'মাস্টার্স কোর্সের মেয়াদ', ''),
  ];

  static const districts = [
    'Bagerhat','Bandarban','Barguna','Barishal','Bhola','Bogura','Brahmanbaria','Chandpur',
    'Chapai Nawabganj','Chattogram','Chuadanga',"Cox's Bazar",'Cumilla','Dhaka','Dinajpur',
    'Faridpur','Feni','Gaibandha','Gazipur','Gopalganj','Habiganj','Jamalpur','Jashore',
    'Jhalakathi','Jhenaidah','Joypurhat','Khagrachhari','Khulna','Kishoreganj','Kurigram',
    'Kushtia','Lakshmipur','Lalmonirhat','Madaripur','Magura','Manikganj','Meherpur',
    'Moulvibazar','Munshiganj','Mymensingh','Naogaon','Narail','Narayanganj','Narsingdi',
    'Natore','Netrokona','Nilphamari','Noakhali','Pabna','Panchagarh','Patuakhali',
    'Pirojpur','Rajbari','Rajshahi','Rangamati','Rangpur','Satkhira','Shariatpur',
    'Sherpur','Sirajganj','Sunamganj','Sylhet','Tangail','Thakurgaon',
  ];
  static const boards = [
    'Barishal','Chattogram','Cumilla','Dhaka','Dinajpur','Jashore','Madrasah','Mymensingh',
    'Rajshahi','Sylhet','Open University','Edexcel International','Cambridge International - IGCE',
    'Pharmacy Council of Bangladesh','The State Medical Faculty of Bangladesh',
    'Bangladesh Technical Education Board (BTEB)','Other',
  ];
  static List<String> get years => [for (var y = 2026; y >= 2004; y--) '$y'];
  static const groups = [
    'Science','Humanities','Business Studies','General','Other',
    'Agriculture','Home Economics','Islamic Studies','Music','Arts and Crafts',
  ];
  static const universities = [
    'National University','Bangladesh Open University','University of Dhaka','University of Rajshahi',
    'University of Chittagong','Jahangirnagar University','Jagannath University','Khulna University',
    'University of Barisal','Comilla University','Begum Rokeya University, Rangpur',
    'Jessore University of Science & Technology','Jatiya Kabi Kazi Nazrul Islam University',
    'Islamic University','Shahjalal University of Science & Technology',
    'Hajee Mohammad Danesh Science & Technology University','Pabna University of Science and Technology',
    'Mawlana Bhashani Science and Technology University','Noakhali Science & Technology University',
    'Patuakhali Science And Technology University','Bangladesh Agricultural University,Mymensingh',
    'Sher-e-Bangla Agricultural University','Sylhet Agricultural University',
    'Bangladesh University of Engineering & Technology','Chittagong University of Engineering & Technology',
    'Khulna University of Engineering and Technology','Rajshahi University of Engineering & Technology',
    'Dhaka University of Engineering & Technology','Bangladesh University of Professionals',
    'Bangladesh University of Textiles','Dhaka Medical College','Sir Salimullah Medical College',
    'Mymensingh Medical College','Rajshahi Medical College','Khulna Medical College',
    'Sylhet MAG Osmani Medical College','Chittagong Medical College','Rangpur Medical College',
    'North South University','BRAC University','East West University','Independent University, Bangladesh',
    'American International University Bangladesh','Daffodil International University',
    'United International University','Ahsanullah University of Science and Technology',
    'International Islamic University, Chittagong','University of Asia Pacific','Southeast University',
    'Green University of Bangladesh','University of Liberal Arts Bangladesh','Stamford University, Bangladesh',
    'ASA University Bangladesh','City University','Dhaka International University','Eastern University',
    'Manarat International University','Northern University Bangladesh','Primeasia University',
    'Sonargaon University','Uttara University','Varendra University','World University of Bangladesh','Other',
  ];

  static Map<String, List<String>> get options => {
        'gender': ['Male', 'Female', 'Third Gender'],
        'religion': ['Islam', 'Hinduism', 'Buddhism', 'Christianity', 'Other'],
        'nationality': ['Bangladeshi'],
        'maritalStatus': ['Single', 'Married', 'Other'],
        'quota': [
          'Not Applicable', 'Child of Freedom Fighter', 'Child of Martyred Freedom Fighter',
          'Child of War Heroine (Birangana)', 'Physically Challenged', 'Ethnic Minority', 'Third Gender',
        ],
        'departmentalStatus': [
          'Not Applicable', 'Govt. Employee', 'Semi Govt. Employee', 'Autonomous', 'Departmental Candidate',
        ],
        'presentDistrict': districts,
        'permanentDistrict': districts,
        'jscExam': ['J.S.C', 'J.D.C', 'J.S.C Equivalent', 'J.D.C Equivalent'],
        'sscExam': ['S.S.C', 'Dakhil', 'S.S.C Vocational', 'O Level/Cambridge', 'S.S.C Equivalent', 'Dakhil Vocational'],
        'hscExam': ['H.S.C', 'Alim', 'Business Management', 'Diploma-in-Engineering', 'A Level/Sr. Cambridge', 'H.S.C Equivalent', 'Diploma in Medical Technology', 'H.S.C Vocational', 'H.S.C (BM)', 'Diploma in Pharmacy'],
        'jscGroup': groups,
        'sscGroup': groups,
        'hscGroup': groups,
        'jscBoard': boards,
        'sscBoard': boards,
        'hscBoard': ['DIBS (Dhaka)', ...boards],
        'jscResultType': ['GPA(out of 5)', 'GPA(out of 4)', '1st Division', '2nd Division', '3rd Division', 'Passed'],
        'sscResultType': ['GPA(out of 5)', 'GPA(out of 4)', '1st Division', '2nd Division', '3rd Division'],
        'hscResultType': ['GPA(out of 5)', 'GPA(out of 4)', '1st Division', '2nd Division', '3rd Division', 'Passed'],
        'gradResultType': ['CGPA(out of 4)', 'CGPA(out of 5)', '1st Class', '2nd Class', 'Passed'],
        'mastersResultType': ['CGPA(out of 4)', 'CGPA(out of 5)', '1st Class', '2nd Class', '3rd Class'],
        'jscYear': years,
        'sscYear': years,
        'hscYear': years,
        'gradYear': years,
        'mastersYear': years,
        'gradExam': ['B.Sc Engineering', 'B.Sc in Agricultural Science', 'M.B.B.S./B.D.S', 'Honors', 'Pass Course', 'Fazil', 'B.B.A', 'Graduation Equivalent'],
        'mastersExam': ['M.A', 'M.S.S', 'M.Sc', 'M.Com', 'M.B.A', 'L.L.M', 'Kamil', 'Masters Equivalent'],
        'gradUniversity': universities,
        'mastersUniversity': universities,
        'gradSubject': ['B.A', 'B.B.A', 'B.B.S', 'B.com', 'B.S.S', 'B.Sc', 'L.L.B', 'Other'],
        'mastersSubject': ['M.A', 'M.B.A', 'M.S.S', 'M.Com', 'M.Sc', 'L.L.M', 'Other'],
        'gradDuration': ['03 Years', '04 Years', '05 Years'],
        'mastersDuration': ['01 Year', '1.5 Years', '02 Years', '2.5 Years', '03 Years', '3+ Years'],
      };

  static String labelOf(String key) {
    switch (key) {
      case 'nidHas':
        return 'National ID (Yes/No)';
      case 'birthRegHas':
        return 'Birth Registration (Yes/No)';
      case 'passportHas':
        return 'Passport ID (Yes/No)';
      case 'gradApplicable':
        return 'Graduation — If Applicable';
      case 'mastersApplicable':
        return 'Masters — If Applicable';
    }
    for (final f in fields) {
      if (f.key == key) return f.label;
    }
    return key;
  }

  /// লক্ষ্য পদের অপশন (প্রোফাইলে ১টা বা ২টা বাছা যায়)।
  static const targetPosts = [
    'কম্পিউটার অপারেটর',
    'অফিস সহকারী কাম কম্পিউটার মুদ্রাক্ষরিক',
    'অফিস সহায়ক',
    'হিসাব সহকারী',
    'নিরাপত্তা প্রহরী',
    'গাড়ি চালক',
    'প্রাথমিক শিক্ষক',
    'ব্যাংক অফিসার',
    'অন্যান্য',
  ];

  /// লক্ষ্য পদ → মিল খোঁজার কীওয়ার্ড (বাংলা + English)।
  static const targetKeywords = <String, List<String>>{
    'কম্পিউটার অপারেটর': ['কম্পিউটার অপারেটর', 'computer operator', 'ডাটা এন্ট্রি', 'data entry'],
    'অফিস সহকারী কাম কম্পিউটার মুদ্রাক্ষরিক': [
      'অফিস সহকারী কাম কম্পিউটার', 'মুদ্রাক্ষরিক', 'office assistant cum computer', 'typist', 'টাইপিস্ট',
    ],
    'অফিস সহায়ক': ['অফিস সহায়ক', 'office support', 'office assistant'],
    'হিসাব সহকারী': ['হিসাব সহকারী', 'accounts assistant', 'account assistant', 'হিসাবরক্ষক'],
    'নিরাপত্তা প্রহরী': ['নিরাপত্তা প্রহরী', 'security guard', 'প্রহরী'],
    'গাড়ি চালক': ['গাড়ি চালক', 'driver', 'চালক'],
    'প্রাথমিক শিক্ষক': ['প্রাথমিক শিক্ষক', 'primary teacher', 'সহকারী শিক্ষক', 'assistant teacher'],
    'ব্যাংক অফিসার': ['ব্যাংক', 'bank', 'officer'],
  };
}

/// একটি সার্কুলারের ভেতরের একটি পদ।
class Designation {
  final String id;
  final String titleBn;
  final String titleEn;
  final int? vacancy;
  final String applyUrl;
  final String detailsUrl;
  final int primaryId;

  const Designation({
    required this.id,
    required this.titleBn,
    required this.titleEn,
    this.vacancy,
    required this.applyUrl,
    required this.detailsUrl,
    this.primaryId = 0,
  });

  String get title => titleBn.isNotEmpty ? titleBn : titleEn;

  Map<String, dynamic> toJson() => {
        'id': id, 'bn': titleBn, 'en': titleEn, 'vac': vacancy,
        'apply': applyUrl, 'details': detailsUrl, 'pid': primaryId,
      };

  factory Designation.fromJson(Map<String, dynamic> j) => Designation(
        id: j['id']?.toString() ?? '',
        titleBn: j['bn']?.toString() ?? '',
        titleEn: j['en']?.toString() ?? '',
        vacancy: (j['vac'] as num?)?.toInt(),
        applyUrl: j['apply']?.toString() ?? '',
        detailsUrl: j['details']?.toString() ?? '',
        primaryId: (j['pid'] as num?)?.toInt() ?? 0,
      );
}

/// একটি প্রতিষ্ঠানের সার্কুলার (একাধিক পদসহ)।
class Circular {
  final String id;
  final String orgName;
  final String orgNameBn;
  final DateTime? deadline;
  final List<Designation> designations;

  const Circular({
    required this.id,
    required this.orgName,
    required this.orgNameBn,
    this.deadline,
    required this.designations,
  });

  String get org => orgNameBn.isNotEmpty ? orgNameBn : orgName;
  int get totalVacancy =>
      designations.fold(0, (s, d) => s + (d.vacancy ?? 0));
  /// শেষ তারিখ পর্যন্ত বাকি দিন (তারিখ ধরে হিসাব, অফলাইনেও চলবে)।
  /// ০ = আজই শেষ দিন, ঋণাত্মক = মেয়াদ শেষ।
  int? get daysLeft {
    if (deadline == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dl = DateTime(deadline!.year, deadline!.month, deadline!.day);
    return dl.difference(today).inDays;
  }

  bool get isExpired => (daysLeft ?? 0) < 0;

  Map<String, dynamic> toJson() => {
        'id': id, 'org': orgName, 'orgBn': orgNameBn,
        'dl': deadline?.toIso8601String(),
        'des': designations.map((d) => d.toJson()).toList(),
      };

  factory Circular.fromJson(Map<String, dynamic> j) => Circular(
        id: j['id']?.toString() ?? '',
        orgName: j['org']?.toString() ?? '',
        orgNameBn: j['orgBn']?.toString() ?? '',
        deadline: DateTime.tryParse(j['dl']?.toString() ?? ''),
        designations: ((j['des'] as List?) ?? const [])
            .map((e) => Designation.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

/// সেভ করা ডকুমেন্ট (ছবি, স্বাক্ষর, NID, সার্টিফিকেট ইত্যাদি)।
class DocumentEntry {
  final String id;
  final String type;
  final String name;
  final String path;
  // কোন প্রোফাইলের ডকুমেন্ট (ছবি/স্বাক্ষর)। খালি = পুরনো global
  // ডকুমেন্ট, শুধু ডিফল্ট প্রোফাইলের বলে ধরা হবে।
  final String profileId;

  const DocumentEntry({
    required this.id,
    required this.type,
    required this.name,
    required this.path,
    this.profileId = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'name': name,
        'path': path,
        'profileId': profileId,
      };

  factory DocumentEntry.fromJson(Map<String, dynamic> j) => DocumentEntry(
        id: j['id']?.toString() ?? '',
        type: j['type']?.toString() ?? '',
        name: j['name']?.toString() ?? '',
        path: j['path']?.toString() ?? '',
        profileId: j['profileId']?.toString() ?? '',
      );

  static const types = [
    'ছবি (Photo)', 'স্বাক্ষর (Signature)', 'NID', 'জন্মনিবন্ধন',
    'SSC সার্টিফিকেট', 'HSC সার্টিফিকেট', 'স্নাতক সার্টিফিকেট', 'অন্যান্য',
  ];
}
