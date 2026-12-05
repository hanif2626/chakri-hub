import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../data/sample_data.dart';
import '../models/models.dart';
import '../services/profile_store.dart';

const _gradients = [
  [Color(0xFFF97316), Color(0xFFEC4899)],
  [Color(0xFF0EA5A5), Color(0xFF22C55E)],
  [Color(0xFF38BDF8), Color(0xFF6366F1)],
  [Color(0xFFF59E0B), Color(0xFFEF4444)],
];

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _grade = 'সব গ্রেড';
  String _education = 'সব শিক্ষা';
  String _district = 'সব জেলা';

  List<Circular> get _filtered => sampleCirculars.where((c) {
        if (_grade != 'সব গ্রেড' && c.grade != int.parse(_grade)) return false;
        if (_education != 'সব শিক্ষা' && c.education != _education) return false;
        if (_district != 'সব জেলা' && c.district != _district) return false;
        return true;
      }).toList();

  Widget _filter(String label, String value, List<String> items, ValueChanged<String> onChanged) {
    return DropdownButton<String>(
      value: value,
      hint: Text(label),
      items: items.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
      onChanged: (v) => onChanged(v!),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('চাকুরি Hub')),
      body: Column(
        children: [
          Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                  colors: [Color(0xFF0EA5A5), Color(0xFFF97316)]),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Row(
              children: [
                Icon(Icons.rocket_launch, color: Colors.white, size: 36),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'যোগ্যতা অনুযায়ী সার্কুলার পাও, সহজে আবেদন করো',
                    style: TextStyle(color: Colors.white, fontSize: 16),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _filter('গ্রেড', _grade, ['সব গ্রেড', '16', '17', '18', '19', '20'],
                    (v) => setState(() => _grade = v)),
                _filter('শিক্ষা', _education, ['সব শিক্ষা', 'SSC', 'HSC', 'স্নাতক'],
                    (v) => setState(() => _education = v)),
                _filter('জেলা', _district, ['সব জেলা', 'জয়পুরহাট', 'ঢাকা', 'সারাদেশ'],
                    (v) => setState(() => _district = v)),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: _filtered.length,
              itemBuilder: (context, i) {
                final c = _filtered[i];
                final colors = _gradients[i % _gradients.length];
                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: ListTile(
                    leading: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: colors),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.work, color: Colors.white),
                    ),
                    title: Text(c.post),
                    subtitle: Text('${c.institution} • গ্রেড ${c.grade} • পদ ${c.vacancies}টি'),
                    trailing: Chip(
                      label: Text('${c.daysLeft} দিন বাকি'),
                      backgroundColor: c.daysLeft <= 7 ? Colors.red.shade100 : Colors.green.shade100,
                    ),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => ApplyScreen(circular: c)),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class ApplyScreen extends StatelessWidget {
  final Circular circular;
  const ApplyScreen({super.key, required this.circular});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('আবেদন')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(circular.post, style: Theme.of(context).textTheme.titleLarge),
            Text(circular.institution),
            const SizedBox(height: 16),
            const Text('ধাপ ১: নিচের বোতামে আবেদন পেজ Chrome-এ খুলবে।'),
            const Text('ধাপ ২: নামের ঘরে ট্যাপ করে প্রোফাইল অটোফিল চালাও।'),
            const Text('ধাপ ৩: Upazila ও Group নিজে বেছে নাও, তারপর যাচাই করে Submit করো।'),
            const SizedBox(height: 24),
            FilledButton.icon(
              icon: const Icon(Icons.open_in_browser),
              label: const Text('Chrome-এ আবেদন খোলো'),
              onPressed: () async {
                final uri = Uri.parse(circular.applyUrl);
                if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
                  await Clipboard.setData(ClipboardData(text: circular.applyUrl));
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class ProfileListScreen extends StatefulWidget {
  const ProfileListScreen({super.key});
  @override
  State<ProfileListScreen> createState() => _ProfileListScreenState();
}

class _ProfileListScreenState extends State<ProfileListScreen> {
  final _store = ProfileStore();
  List<ApplicantProfile> _profiles = [];

  @override
  void initState() {
    super.initState();
    _store.load().then((p) => setState(() => _profiles = p));
  }

  Future<void> _save() => _store.save(_profiles);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('প্রোফাইল')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('নতুন প্রোফাইল'),
        onPressed: () async {
          setState(() => _profiles.add(
              ApplicantProfile(id: 'p${DateTime.now().millisecondsSinceEpoch}')));
          await _save();
        },
      ),
      body: ListView.builder(
        itemCount: _profiles.length,
        itemBuilder: (context, i) {
          final p = _profiles[i];
          return ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person)),
            title: Text(p.profileName),
            subtitle: Text(p.isDefault ? 'ডিফল্ট প্রোফাইল' : 'সাধারণ প্রোফাইল'),
            trailing: p.isDefault
                ? const Icon(Icons.check_circle, color: Colors.green)
                : TextButton(
                    child: const Text('ডিফল্ট করো'),
                    onPressed: () async {
                      setState(() {
                        for (final x in _profiles) {
                          x.isDefault = x.id == p.id;
                        }
                      });
                      await _save();
                    },
                  ),
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => ProfileEditScreen(profile: p)),
              );
              await _save();
              setState(() {});
            },
          );
        },
      ),
    );
  }
}

class ProfileEditScreen extends StatelessWidget {
  final ApplicantProfile profile;
  const ProfileEditScreen({super.key, required this.profile});

  Widget _field(String label, String value, ValueChanged<String> onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: TextFormField(
        initialValue: value,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        onChanged: onChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('প্রোফাইল সম্পাদনা')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _field('প্রোফাইলের নাম', profile.profileName, (v) => profile.profileName = v),
          const Divider(),
          const Text('মৌলিক তথ্য', style: TextStyle(fontWeight: FontWeight.bold)),
          _field('Applicant Name (EN)', profile.nameEn, (v) => profile.nameEn = v),
          _field('আবেদনকারীর নাম (বাংলা)', profile.nameBn, (v) => profile.nameBn = v),
          _field('Father Name (EN)', profile.fatherEn, (v) => profile.fatherEn = v),
          _field('পিতার নাম (বাংলা)', profile.fatherBn, (v) => profile.fatherBn = v),
          _field('Mother Name (EN)', profile.motherEn, (v) => profile.motherEn = v),
          _field('মাতার নাম (বাংলা)', profile.motherBn, (v) => profile.motherBn = v),
          _field('Date of Birth (dd/mm/yyyy)', profile.dob, (v) => profile.dob = v),
          _field('National ID Number', profile.nid, (v) => profile.nid = v),
          _field('Mobile Number', profile.mobile, (v) => profile.mobile = v),
          _field('Email', profile.email, (v) => profile.email = v),
          const Divider(),
          const Text('ঠিকানা', style: TextStyle(fontWeight: FontWeight.bold)),
          _field('Present Address', profile.presentAddress, (v) => profile.presentAddress = v),
          _field('Permanent Address', profile.permanentAddress, (v) => profile.permanentAddress = v),
          const Divider(),
          const Text('SSC', style: TextStyle(fontWeight: FontWeight.bold)),
          _field('Examination', profile.sscExam, (v) => profile.sscExam = v),
          _field('Group', profile.sscGroup, (v) => profile.sscGroup = v),
          _field('Result', profile.sscResult, (v) => profile.sscResult = v),
          const Text('HSC', style: TextStyle(fontWeight: FontWeight.bold)),
          _field('Examination', profile.hscExam, (v) => profile.hscExam = v),
          _field('Group', profile.hscGroup, (v) => profile.hscGroup = v),
          _field('Result', profile.hscResult, (v) => profile.hscResult = v),
          const Divider(),
          const Text('স্নাতক / মাস্টার্স', style: TextStyle(fontWeight: FontWeight.bold)),
          _field('Graduation', profile.graduation, (v) => profile.graduation = v),
          _field('Masters', profile.masters, (v) => profile.masters = v),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('সেভ করো'),
          ),
        ],
      ),
    );
  }
}

class AutofillOnboardingScreen extends StatelessWidget {
  const AutofillOnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const steps = [
      'ফোনের Settings খোলো।',
      'Autofill service অপশনে যাও।',
      'চাকুরি Hub বেছে নাও।',
      'Chrome-এ "Autofill using another service" চালু করো।',
      'এবার আবেদন ফর্মে নামের ঘরে ট্যাপ করলেই প্রোফাইল আসবে।',
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('অটোফিল চালু করো')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Icon(Icons.auto_fix_high, size: 64, color: Colors.deepPurple),
          const SizedBox(height: 12),
          const Text(
            'একবার অটোফিল চালু করলে প্রতিটি আবেদন ফর্ম প্রোফাইল দিয়ে দ্রুত পূরণ হবে।',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          for (var i = 0; i < steps.length; i++)
            ListTile(
              leading: CircleAvatar(child: Text('${i + 1}')),
              title: Text(steps[i]),
            ),
          const SizedBox(height: 16),
          FilledButton.icon(
            icon: const Icon(Icons.settings),
            label: const Text('Settings-এ যাও'),
            onPressed: () async {
              const channel = MethodChannel('chakrihub/settings');
              try {
                await channel.invokeMethod('openAutofillSettings');
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Settings → Autofill service থেকে চালু করো')),
                  );
                }
              }
            },
          ),
        ],
      ),
    );
  }
}

class DocumentsScreen extends StatelessWidget {
  const DocumentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const docs = [
      ('ছবি', Icons.photo),
      ('স্বাক্ষর', Icons.draw),
      ('SSC সার্টিফিকেট', Icons.school),
      ('HSC সার্টিফিকেট', Icons.school),
      ('NID কার্ড', Icons.badge),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('ডকুমেন্ট')),
      body: ListView.builder(
        itemCount: docs.length,
        itemBuilder: (context, i) => ListTile(
          leading: Icon(docs[i].$2),
          title: Text(docs[i].$1),
          subtitle: const Text('এখনো যোগ করা হয়নি'),
          trailing: IconButton(
            icon: const Icon(Icons.add_circle_outline),
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('পরের সংস্করণে ফাইল যোগ করা যাবে')),
            ),
          ),
        ),
      ),
    );
  }
}

class TrackerScreen extends StatefulWidget {
  const TrackerScreen({super.key});
  @override
  State<TrackerScreen> createState() => _TrackerScreenState();
}

class _TrackerScreenState extends State<TrackerScreen> {
  final _store = ProfileStore();
  Set<String> _applied = {};

  @override
  void initState() {
    super.initState();
    _store.loadApplied().then((s) => setState(() => _applied = s));
  }

  @override
  Widget build(BuildContext context) {
    final sorted = [...sampleCirculars]..sort((a, b) => a.deadline.compareTo(b.deadline));
    return Scaffold(
      appBar: AppBar(title: const Text('আবেদন ট্র্যাকার')),
      body: ListView.builder(
        itemCount: sorted.length,
        itemBuilder: (context, i) {
          final c = sorted[i];
          final applied = _applied.contains(c.id);
          return ListTile(
            title: Text(c.post),
            subtitle: Text('${c.institution} • শেষ তারিখে ${c.daysLeft} দিন বাকি'),
            trailing: FilterChip(
              label: Text(applied ? 'Applied' : 'Not Applied'),
              selected: applied,
              onSelected: (v) async {
                setState(() => v ? _applied.add(c.id) : _applied.remove(c.id));
                await _store.saveApplied(_applied);
              },
            ),
          );
        },
      ),
    );
  }
}
