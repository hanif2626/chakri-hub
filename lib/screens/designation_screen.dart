import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_controller.dart';
import '../models/models.dart';
import '../services/autofill_status_service.dart';
import 'apply_filler_screen.dart';
import '../utils/open_external.dart';

/// সার্কুলারের পদগুলোর তালিকা। পদে Apply চাপলে আবেদনের ধাপ খোলে।
class DesignationScreen extends StatelessWidget {
  final AppController controller;
  final Circular circular;
  const DesignationScreen({
    super.key,
    required this.controller,
    required this.circular,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(circular.org)),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: circular.designations.length,
          itemBuilder: (context, i) {
            final d = circular.designations[i];
            final applied = controller.isApplied(d.id);
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      d.title,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    if (d.titleEn.isNotEmpty && d.titleEn != d.title)
                      Text(
                        d.titleEn,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    const SizedBox(height: 6),
                    if (d.vacancy != null)
                      Text('পদসংখ্যা: ${bnNum(d.vacancy)}টি'),
                    if (circular.deadline != null)
                      Text('শেষ তারিখ: ${bnDate(circular.deadline)}'),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ApplyGuideScreen(
                                  controller: controller,
                                  circular: circular,
                                  designation: d,
                                ),
                              ),
                            ),
                            icon: const Icon(Icons.send),
                            label: const Text('Apply'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        FilterChip(
                          label: Text(
                            applied ? 'আবেদন করা হয়েছে' : 'আবেদন হয়নি',
                          ),
                          selected: applied,
                          onSelected: (v) => controller.setApplied(d.id, v),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () => _openPastQuestions(context, d),
                      icon: const Icon(Icons.menu_book),
                      label: const Text('বিগত সালের প্রশ্ন দেখুন'),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _openPastQuestions(
      BuildContext context, Designation d) async {
    final title = d.titleEn.isNotEmpty ? d.titleEn : d.title;
    final uri = Uri.parse(
        'smartstudy://qbank-post/${Uri.encodeComponent(title)}');
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      opened = false;
    }
    if (!opened && context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('SmartStudy ইনস্টল করুন'),
          content: const Text(
              'বিগত সালের প্রশ্ন দেখতে SmartStudy অ্যাপ লাগবে। ইনস্টল করে আবার এই বাটনে চাপ দিলে সরাসরি এই পদের প্রশ্নব্যাংক খুলবে।'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('পরে')),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                openExternal(
                  context,
                  'https://github.com/hanif4343/smartstudybd/releases/download/v1.3-b9913/SmartStudy-v1.3-b9913.apk',
                  failMessage:
                      'ডাউনলোড লিংক খোলা যায়নি। ব্রাউজার আছে কিনা দেখুন।',
                );
              },
              child: const Text('ডাউনলোড করুন'),
            ),
          ],
        ),
      );
    }
  }
}

/// আবেদনের ধাপ: প্রোফাইলের বাকি ঘর দেখিয়ে ইন-অ্যাপ ফিলারে ফর্ম খোলে।
class ApplyGuideScreen extends StatelessWidget {
  final AppController controller;
  final Circular circular;
  final Designation designation;
  const ApplyGuideScreen({
    super.key,
    required this.controller,
    required this.circular,
    required this.designation,
  });

  String get _formUrl => designation.applyUrl.isNotEmpty
      ? designation.applyUrl
      : designation.detailsUrl;

  void _openFiller(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ApplyFillerScreen(
          controller: controller,
          circular: circular,
          designation: designation,
          url: _formUrl,
        ),
      ),
    );
  }

  Future<void> _openForm() => openExternal(
        context,
        _formUrl,
        failMessage: 'আবেদনের পেজ খোলা যায়নি। ব্রাউজার আছে কিনা দেখুন।',
      );

  @override
  Widget build(BuildContext context) {
    final profile = controller.defaultProfile;
    final missing = profile.missingTeletalkLabels();
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('আবেদন করুন')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            designation.title,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(circular.org, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 20),
          if (missing.isEmpty)
            Card(
              color: theme.colorScheme.primaryContainer,
              child: const ListTile(
                leading: Icon(Icons.check_circle),
                title: Text('প্রোফাইল সম্পূর্ণ আছে'),
                subtitle: Text('ফর্মে এক ট্যাপেই তথ্য বসবে।'),
              ),
            )
          else
            Card(
              color: theme.colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'প্রোফাইলে এই ঘরগুলো বাকি আছে:',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final label in missing) Text('• $label'),
                    const SizedBox(height: 8),
                    const Text(
                      'ফর্মে এগুলো হাতে লিখতে হবে, অথবা আগে প্রোফাইলে পূরণ করে নিন।',
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 20),
          Text(
            'কীভাবে আবেদন করবেন',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            '১. নিচের বোতামে চাপ দিলে আবেদনের ফর্ম অ্যাপের ভেতরেই খুলবে।\n'
            '২. “প্রোফাইল দিয়ে পূরণ করুন” চাপলে ঘরগুলো একে একে ভরবে — Upazila ও Group-সহ।\n'
            '৩. বাকি ঘর থাকলে তালিকা দেখাবে, সেগুলো হাতে পূরণ করুন।\n'
            '৪. ছবি ও স্বাক্ষর নিজে বেছে দিন।\n'
            '৫. সব মিলিয়ে দেখে Submit করুন, তারপর এখানে এসে “আবেদন করা হয়েছে” টিক দিন।',
          ),
          const SizedBox(height: 20),
          FutureBuilder<AutofillStatus>(
            future: AutofillStatusService.load(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const SizedBox.shrink();
              final status = snapshot.data!;
              final label = status.currentLabel;
              return Card(
                child: ListTile(
                  leading: Icon(
                    status.isJobHub ? Icons.check_circle : Icons.info_outline,
                  ),
                  title: Text(
                    status.isJobHub
                        ? 'Job Hub অটোফিল চালু আছে'
                        : 'পাসওয়ার্ড ম্যানেজার বদলাতে হবে না',
                  ),
                  subtitle: Text(
                    status.isJobHub
                        ? 'Chrome-এ খুললেও প্রোফাইল আসতে পারে; তবু অ্যাপের ভেতরে পূরণ করলে Upazila ও Group-সহ ধাপে ধাপে ভরবে।'
                        : label != null && label.isNotEmpty
                        ? 'বর্তমান অটোফিল: $label। এই ফর্ম অ্যাপের ভেতরেই পূরণ হবে; Chrome-এ খুললে Job Hub প্রোফাইল আসবে না।'
                        : 'বর্তমান অটোফিল যেটাই থাকুক, এই ফর্ম অ্যাপের ভেতরেই পূরণ হবে; Chrome-এ খুললে Job Hub প্রোফাইল আসবে না।',
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () => _openFiller(context),
            icon: const Icon(Icons.auto_fix_high),
            label: const Text('ফর্ম খুলে পূরণ করুন'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _openForm,
            icon: const Icon(Icons.open_in_browser),
            label: const Text('Chrome-এ খুলুন'),
          ),
          const SizedBox(height: 12),
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) => SwitchListTile(
              title: const Text('আবেদন করা হয়েছে'),
              value: controller.isApplied(designation.id),
              onChanged: (v) => controller.setApplied(designation.id, v),
            ),
          ),
        ],
      ),
    );
  }
}
