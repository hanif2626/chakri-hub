import 'dart:convert';

class Circular {
  final String id;
  final String institution;
  final String post;
  final int grade;
  final String education;
  final String district;
  final int maxAge;
  final DateTime deadline;
  final String applyUrl;
  final int vacancies;

  const Circular({
    required this.id,
    required this.institution,
    required this.post,
    required this.grade,
    required this.education,
    required this.district,
    required this.maxAge,
    required this.deadline,
    required this.applyUrl,
    required this.vacancies,
  });

  int get daysLeft => deadline.difference(DateTime.now()).inDays;
}

class ApplicantProfile {
  String id;
  String profileName;
  bool isDefault;
  String nameEn;
  String nameBn;
  String fatherEn;
  String fatherBn;
  String motherEn;
  String motherBn;
  String dob;
  String nid;
  String mobile;
  String email;
  String presentAddress;
  String permanentAddress;
  String sscExam;
  String sscGroup;
  String sscResult;
  String hscExam;
  String hscGroup;
  String hscResult;
  String graduation;
  String masters;

  ApplicantProfile({
    required this.id,
    this.profileName = 'আমার প্রোফাইল',
    this.isDefault = false,
    this.nameEn = '',
    this.nameBn = '',
    this.fatherEn = '',
    this.fatherBn = '',
    this.motherEn = '',
    this.motherBn = '',
    this.dob = '',
    this.nid = '',
    this.mobile = '',
    this.email = '',
    this.presentAddress = '',
    this.permanentAddress = '',
    this.sscExam = 'S.S.C',
    this.sscGroup = '',
    this.sscResult = '',
    this.hscExam = 'H.S.C',
    this.hscGroup = '',
    this.hscResult = '',
    this.graduation = '',
    this.masters = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'profileName': profileName,
        'isDefault': isDefault,
        'nameEn': nameEn,
        'nameBn': nameBn,
        'fatherEn': fatherEn,
        'fatherBn': fatherBn,
        'motherEn': motherEn,
        'motherBn': motherBn,
        'dob': dob,
        'nid': nid,
        'mobile': mobile,
        'email': email,
        'presentAddress': presentAddress,
        'permanentAddress': permanentAddress,
        'sscExam': sscExam,
        'sscGroup': sscGroup,
        'sscResult': sscResult,
        'hscExam': hscExam,
        'hscGroup': hscGroup,
        'hscResult': hscResult,
        'graduation': graduation,
        'masters': masters,
      };

  factory ApplicantProfile.fromJson(Map<String, dynamic> j) => ApplicantProfile(
        id: j['id'] as String,
        profileName: j['profileName'] as String? ?? 'প্রোফাইল',
        isDefault: j['isDefault'] as bool? ?? false,
        nameEn: j['nameEn'] as String? ?? '',
        nameBn: j['nameBn'] as String? ?? '',
        fatherEn: j['fatherEn'] as String? ?? '',
        fatherBn: j['fatherBn'] as String? ?? '',
        motherEn: j['motherEn'] as String? ?? '',
        motherBn: j['motherBn'] as String? ?? '',
        dob: j['dob'] as String? ?? '',
        nid: j['nid'] as String? ?? '',
        mobile: j['mobile'] as String? ?? '',
        email: j['email'] as String? ?? '',
        presentAddress: j['presentAddress'] as String? ?? '',
        permanentAddress: j['permanentAddress'] as String? ?? '',
        sscExam: j['sscExam'] as String? ?? 'S.S.C',
        sscGroup: j['sscGroup'] as String? ?? '',
        sscResult: j['sscResult'] as String? ?? '',
        hscExam: j['hscExam'] as String? ?? 'H.S.C',
        hscGroup: j['hscGroup'] as String? ?? '',
        hscResult: j['hscResult'] as String? ?? '',
        graduation: j['graduation'] as String? ?? '',
        masters: j['masters'] as String? ?? '',
      );

  String encode() => jsonEncode(toJson());
}

class ApplicationRecord {
  final String circularId;
  bool applied;
  ApplicationRecord({required this.circularId, this.applied = false});
}
