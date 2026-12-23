import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../app_controller.dart';
import 'crop_screen.dart';
import '../data/upazilas.dart';
import '../models/models.dart';
import 'policy_screen.dart';

const teletalkGreen = Color(0xFF009444);

class ProfileListScreen extends StatelessWidget {
  final AppController controller;
  const ProfileListScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('প্রোফাইল'),
        backgroundColor: teletalkGreen,
        foregroundColor: Colors.white,
      ),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(12),
          children: [
            for (final p in controller.profiles)
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: teletalkGreen,
                    backgroundImage: p.photoPath.isNotEmpty
                        ? FileImage(File(p.photoPath))
                        : null,
                    child: p.photoPath.isEmpty
                        ? const Icon(Icons.person, color: Colors.white)
                        : null,
                  ),
                  title: Text(p.profileName),
                  subtitle: Text(
                    [
                      if (p.isDefault) 'ডিফল্ট',
                      if (p.targets.isNotEmpty)
                        'লক্ষ্য: ${p.targets.join(' • ')}',
                      if (p.missingTeletalkLabels().isNotEmpty)
                        '${bnNum(p.missingTeletalkLabels().length)}টি ঘর বাকি',
                    ].join('\n'),
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) async {
                      if (v == 'default') {
                        await controller.setDefaultProfile(p.id);
                      } else if (v == 'delete') {
                        await controller.deleteProfile(p.id);
                      }
                    },
                    itemBuilder: (_) => [
                      if (!p.isDefault)
                        const PopupMenuItem(
                          value: 'default',
                          child: Text('ডিফল্ট করুন'),
                        ),
                      if (controller.profiles.length > 1)
                        const PopupMenuItem(
                          value: 'delete',
                          child: Text('মুছে ফেলুন'),
                        ),
                    ],
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          ProfileEditScreen(
                            key: ValueKey(p.id),
                            controller: controller,
                            profile: p,
                          ),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.policy_outlined),
                title: const Text('নীতি ও শর্তাবলি'),
                subtitle: const Text('সরকারি অ্যাপ নয় — সব নীতি আবার পড়ুন'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const PolicyScreen(readOnly: true),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              // নতুন প্রোফাইল বানিয়েই সরাসরি সেটার সম্পাদনা পর্দা
              // খুলবে, যাতে ভুল করে আগের (ডিফল্ট) প্রোফাইল সম্পাদনা
              // না হয়ে যায়।
              onPressed: () async {
                final profile = await controller.addProfile();
                if (!context.mounted) return;
                await Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ProfileEditScreen(
                      key: ValueKey(profile.id),
                      controller: controller,
                      profile: profile,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.add),
              label: const Text('নতুন প্রোফাইল'),
            ),
          ],
        ),
      ),
    );
  }
}

class ProfileEditScreen extends StatefulWidget {
  final AppController controller;
  final ApplicantProfile profile;
  const ProfileEditScreen({
    super.key,
    required this.controller,
    required this.profile,
  });

  @override
  State<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends State<ProfileEditScreen> {
  final Map<String, TextEditingController> _text = {};
  late String _target1;
  late String _target2;

  @override
  void initState() {
    super.initState();
    for (final f in ApplicantProfile.fields) {
      if (!ApplicantProfile.options.containsKey(f.key)) {
        _text[f.key] = TextEditingController(text: widget.profile.get(f.key));
      }
    }
    _target1 = widget.profile.target1;
    _target2 = widget.profile.target2;
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ছবি/স্বাক্ষর এই প্রোফাইলের নিজের — অন্য প্রোফাইলেরটা নয়।
  String? _pathOf(String typePart) {
    final path = typePart.contains('স্বাক্ষর')
        ? widget.profile.signaturePath
        : widget.profile.photoPath;
    return path.isEmpty ? null : path;
  }

  Future<void> _pickDoc(String type) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: false,
    );
    final path = result?.files.first.path;
    if (path == null || !mounted) return;
    // আগে ব্যবহারকারী ক্রপ করে অংশ বাছবেন, তারপর মাপ ঠিক করে নতুন কপি।
    final cropped = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => CropScreen(
          sourcePath: path,
          isSignature: type.contains('স্বাক্ষর'),
        ),
      ),
    );
    if (cropped == null || !mounted) return;
    // শুধু এই প্রোফাইলেই বসবে; অন্য প্রোফাইলের ছবি/স্বাক্ষর
    // বদলাবে না।
    if (type.contains('স্বাক্ষর')) {
      widget.profile.signaturePath = cropped;
    } else {
      widget.profile.photoPath = cropped;
    }
    await widget.controller.saveProfiles();
    await widget.controller.addDocument(DocumentEntry(
      id: 'doc${DateTime.now().millisecondsSinceEpoch}',
      type: type,
      name: cropped.split('/').last,
      path: cropped,
      profileId: widget.profile.id,
    ));
    if (!mounted) return;
    setState(() {});
    final isSign = type.contains('স্বাক্ষর');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle, color: Colors.white),
            const SizedBox(width: 10),
            Text(isSign
                ? 'স্বাক্ষর যোগ হয়েছে ✅'
                : 'ছবি যোগ হয়েছে ✅'),
          ],
        ),
        backgroundColor: teletalkGreen,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _photoSignSection() {
    final photo = _pathOf('ছবি');
    final sign = _pathOf('স্বাক্ষর');
    return _section('ছবি ও স্বাক্ষর', [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: teletalkGreen, width: 3),
            ),
            child: CircleAvatar(
              radius: 42,
              backgroundColor: const Color(0xFFE8F5E9),
              backgroundImage:
                  photo != null ? FileImage(File(photo)) : null,
              child: photo == null
                  ? const Icon(Icons.person, size: 44, color: teletalkGreen)
                  : null,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      photo == null
                          ? Icons.info_outline
                          : Icons.check_circle,
                      size: 18,
                      color: photo == null ? Colors.orange : teletalkGreen,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      photo == null ? 'ছবি যোগ করা হয়নি' : 'ছবি যোগ করা আছে',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (sign != null)
                  Container(
                    height: 44,
                    width: 150,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(8),
                      color: Colors.white,
                    ),
                    child: Image.file(File(sign), fit: BoxFit.contain),
                  ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      sign == null ? Icons.info_outline : Icons.check_circle,
                      size: 18,
                      color: sign == null ? Colors.orange : teletalkGreen,
                    ),
                    const SizedBox(width: 6),
                    Text(sign == null
                        ? 'স্বাক্ষর যোগ করা হয়নি'
                        : 'স্বাক্ষর যোগ করা আছে'),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _pickDoc('ছবি (Photo)'),
              icon: const Icon(Icons.photo_camera),
              label: Text(photo == null ? 'ছবি যোগ করুন' : 'ছবি বদলান'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _pickDoc('স্বাক্ষর (Signature)'),
              icon: const Icon(Icons.draw),
              label: Text(sign == null ? 'স্বাক্ষর যোগ করুন' : 'স্বাক্ষর বদলান'),
            ),
          ),
        ],
      ),
    ]);
  }

  Future<void> _save() async {
    final p = widget.profile;
    _text.forEach((k, c) => p.set(k, c.text));
    p.target1 = _target1;
    p.target2 = _target2;
    await widget.controller.saveProfiles();
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('প্রোফাইল সেভ হয়েছে')));
      Navigator.of(context).pop();
    }
  }

  DateTime? _parseDob(String raw) {
    final value = raw.trim();
    DateTime? checked(int year, int month, int day) {
      final date = DateTime(year, month, day);
      return date.year == year && date.month == month && date.day == day
          ? date
          : null;
    }

    final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(value);
    if (iso != null) {
      return checked(
        int.parse(iso.group(1)!),
        int.parse(iso.group(2)!),
        int.parse(iso.group(3)!),
      );
    }
    final local = RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})$')
        .firstMatch(value);
    if (local != null) {
      return checked(
        int.parse(local.group(3)!),
        int.parse(local.group(2)!),
        int.parse(local.group(1)!),
      );
    }
    return null;
  }

  String _formatDob(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Future<void> _pickDob() async {
    final controller = _text['dob'];
    final firstDate = DateTime(1950, 1, 1);
    final lastDate = DateTime.now();
    var initialDate =
        _parseDob(controller?.text ?? widget.profile.get('dob')) ??
        DateTime(2000, 1, 1);
    if (initialDate.isBefore(firstDate)) initialDate = firstDate;
    if (initialDate.isAfter(lastDate)) initialDate = lastDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (picked == null || !mounted) return;
    final formatted = _formatDob(picked);
    controller?.text = formatted;
    setState(() => widget.profile.set('dob', formatted));
  }

  Widget _dobField(ProfileField f) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: _text[f.key],
        readOnly: true,
        onTap: _pickDob,
        decoration: InputDecoration(
          labelText: f.label,
          hintText: f.hint.isEmpty ? null : f.hint,
          border: const OutlineInputBorder(),
          suffixIcon: IconButton(
            icon: const Icon(Icons.calendar_month),
            onPressed: _pickDob,
          ),
        ),
      ),
    );
  }

  Widget _upazilaField(ProfileField f, String districtKey) {
    final p = widget.profile;
    final district = p.get(districtKey);
    final list = upazilasByDistrict[district] ?? const <String>[];
    final current = p.get(f.key);
    final opts = [
      ...list,
      if (current.isNotEmpty && !list.contains(current)) current,
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<String>(
        value: opts.contains(current) ? current : null,
        decoration: InputDecoration(
          labelText: f.label,
          hintText: district.isEmpty ? 'আগে জেলা বাছুন' : 'উপজেলা বাছুন',
          border: const OutlineInputBorder(),
        ),
        items: opts
            .map((o) => DropdownMenuItem(value: o, child: Text(o)))
            .toList(),
        onChanged: district.isEmpty
            ? null
            : (v) => setState(() => p.set(f.key, v ?? '')),
      ),
    );
  }

  void _sameAsPresent() {
    final p = widget.profile;
    // টেক্সট ঘরের চলমান লেখাও নিতে হবে (সেভের আগেই চাপা হতে পারে)।
    String val(String k) => _text[k]?.text.trim() ?? p.get(k);
    const pairs = {
      'presentCareOf': 'permanentCareOf',
      'presentVillage': 'permanentVillage',
      'presentDistrict': 'permanentDistrict',
      'presentUpazila': 'permanentUpazila',
      'presentPostOffice': 'permanentPostOffice',
      'presentPostCode': 'permanentPostCode',
    };
    setState(() {
      pairs.forEach((from, to) {
        final v = val(from);
        p.set(to, v);
        if (_text[to] != null) _text[to]!.text = v;
      });
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('বর্তমান ঠিকানাই স্থায়ী ঠিকানায় বসানো হয়েছে')),
    );
  }

  Widget _field(ProfileField f) {
    if (f.key == 'dob') return _dobField(f);
    if (f.key == 'presentUpazila') {
      return _upazilaField(f, 'presentDistrict');
    }
    if (f.key == 'permanentUpazila') {
      return _upazilaField(f, 'permanentDistrict');
    }
    final p = widget.profile;
    final opts = ApplicantProfile.options[f.key];
    if (opts != null) {
      final current = p.get(f.key);
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DropdownButtonFormField<String>(
          value: opts.contains(current) ? current : null,
          decoration: InputDecoration(
            labelText: f.label,
            border: const OutlineInputBorder(),
          ),
          items: opts
              .map((o) => DropdownMenuItem(value: o, child: Text(o)))
              .toList(),
          onChanged: (v) => setState(() {
            p.set(f.key, v ?? '');
            // জেলা বদলালে আগের উপজেলা ওই জেলার না হলে মুছে যাবে।
            final upKey = f.key == 'presentDistrict'
                ? 'presentUpazila'
                : f.key == 'permanentDistrict'
                    ? 'permanentUpazila'
                    : null;
            if (upKey != null &&
                !(upazilasByDistrict[v] ?? const <String>[])
                    .contains(p.get(upKey))) {
              p.set(upKey, '');
            }
          }),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: _text[f.key],
        decoration: InputDecoration(
          labelText: f.label,
          hintText: f.hint.isEmpty ? null : f.hint,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  Widget _yesNo(String key, String label) {
    final p = widget.profile;
    final current = p.valueForAutofill(key);
    const numberKeys = {
      'nidHas': 'nid',
      'birthRegHas': 'birthReg',
      'passportHas': 'passportNo',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'Yes', label: Text('Yes')),
              ButtonSegment(value: 'No', label: Text('No')),
            ],
            selected: current.isEmpty ? <String>{} : {current},
            emptySelectionAllowed: true,
            onSelectionChanged: (s) => setState(() {
              final value = s.isEmpty ? '' : s.first;
              p.set(key, value);
              final numberKey = numberKeys[key];
              if (value == 'No' && numberKey != null) {
                p.set(numberKey, '');
                _text[numberKey]?.clear();
              }
            }),
          ),
        ],
      ),
    );
  }

  Widget _section(String title, List<Widget> children) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade300),
      ),
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: teletalkGreen,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  ProfileField _f(String key) =>
      ApplicantProfile.fields.firstWhere((f) => f.key == key);

  Widget _targetDropdown(
    String label,
    String value,
    ValueChanged<String> onChanged,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<String>(
        value: value.isEmpty ? null : value,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        items: ApplicantProfile.targetPosts
            .map((t) => DropdownMenuItem(value: t, child: Text(t)))
            .toList(),
        onChanged: (v) => onChanged(v ?? ''),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    return Scaffold(
      appBar: AppBar(
        title: Text(p.profileName),
        backgroundColor: teletalkGreen,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _photoSignSection(),
          _section('লক্ষ্য পদ', [
            _targetDropdown(
              'লক্ষ্য পদ ১',
              _target1,
              (v) => setState(() => _target1 = v),
            ),
            _targetDropdown(
              'লক্ষ্য পদ ২ (চাইলে)',
              _target2,
              (v) => setState(() => _target2 = v),
            ),
          ]),
          _section('১. ব্যক্তিগত তথ্য', [
            _field(_f('nameEn')),
            _field(_f('nameBn')),
            _field(_f('fatherEn')),
            _field(_f('fatherBn')),
            _field(_f('motherEn')),
            _field(_f('motherBn')),
            _field(_f('dob')),
            _yesNo('nidHas', 'National ID আছে?'),
            if (p.valueForAutofill('nidHas') == 'Yes') _field(_f('nid')),
            _yesNo('birthRegHas', 'Birth Registration আছে?'),
            if (p.valueForAutofill('birthRegHas') == 'Yes')
              _field(_f('birthReg')),
            _yesNo('passportHas', 'Passport আছে?'),
            if (p.valueForAutofill('passportHas') == 'Yes')
              _field(_f('passportNo')),
            _field(_f('mobile')),
            _field(_f('email')),
            _field(_f('gender')),
            _field(_f('religion')),
            _field(_f('nationality')),
            _field(_f('maritalStatus')),
            if (p.get('maritalStatus').toLowerCase() == 'married')
              _field(_f('spouseName')),
            _field(_f('quota')),
            _field(_f('departmentalStatus')),
          ]),
          _section('২. বর্তমান ঠিকানা', [
            _field(_f('presentCareOf')),
            _field(_f('presentVillage')),
            _field(_f('presentDistrict')),
            _field(_f('presentUpazila')),
            _field(_f('presentPostOffice')),
            _field(_f('presentPostCode')),
          ]),
          _section('৩. স্থায়ী ঠিকানা', [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: OutlinedButton.icon(
                onPressed: _sameAsPresent,
                icon: const Icon(Icons.content_copy),
                label: const Text('Same as Present — বর্তমান ঠিকানাই বসান'),
              ),
            ),
            _field(_f('permanentCareOf')),
            _field(_f('permanentVillage')),
            _field(_f('permanentDistrict')),
            _field(_f('permanentUpazila')),
            _field(_f('permanentPostOffice')),
            _field(_f('permanentPostCode')),
          ]),
          _section('৪. শিক্ষাগত যোগ্যতা — JSC (থাকলে)', [
            _field(_f('jscExam')),
            _field(_f('jscGroup')),
            _field(_f('jscRoll')),
            _field(_f('jscReg')),
            _field(_f('jscBoard')),
            _field(_f('jscYear')),
            _field(_f('jscResultType')),
            _field(_f('jscGpa')),
          ]),
          _section('শিক্ষাগত যোগ্যতা — SSC', [
            _field(_f('sscExam')),
            _field(_f('sscGroup')),
            _field(_f('sscRoll')),
            _field(_f('sscReg')),
            _field(_f('sscBoard')),
            _field(_f('sscYear')),
            _field(_f('sscResultType')),
            _field(_f('sscGpa')),
          ]),
          _section('শিক্ষাগত যোগ্যতা — HSC', [
            _field(_f('hscExam')),
            _field(_f('hscGroup')),
            _field(_f('hscRoll')),
            _field(_f('hscReg')),
            _field(_f('hscBoard')),
            _field(_f('hscYear')),
            _field(_f('hscResultType')),
            _field(_f('hscGpa')),
          ]),
          _section('শিক্ষাগত যোগ্যতা — স্নাতক (থাকলে)', [
            _field(_f('gradExam')),
            _field(_f('gradUniversity')),
            _field(_f('gradSubject')),
            _field(_f('gradYear')),
            _field(_f('gradResultType')),
            _field(_f('gradResult')),
            _field(_f('gradDuration')),
          ]),
          _section('শিক্ষাগত যোগ্যতা — মাস্টার্স (থাকলে)', [
            _field(_f('mastersExam')),
            _field(_f('mastersUniversity')),
            _field(_f('mastersSubject')),
            _field(_f('mastersYear')),
            _field(_f('mastersResultType')),
            _field(_f('mastersResult')),
            _field(_f('mastersDuration')),
          ]),
          FilledButton(
            onPressed: _save,
            style: FilledButton.styleFrom(
              backgroundColor: teletalkGreen,
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
            child: const Text('সেভ করুন'),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
