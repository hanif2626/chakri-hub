import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../app_controller.dart';
import '../models/models.dart';
import '../services/admit_check_service.dart';
import '../services/notice_service.dart';
import '../utils/open_external.dart';
import 'admit_screen.dart';
import 'pdf_screen.dart';
import 'result_pdf_screen.dart';

/// ট্র্যাকার: আমার আবেদন | অ্যাডমিট কার্ড | রেজাল্ট | পরীক্ষার নোটিশ।
/// রেজাল্ট/নোটিশ আবেদন থাকুক বা না থাকুক সবার জন্য দেখানো হয়।
class TrackerScreen extends StatefulWidget {
  final AppController controller;
  const TrackerScreen({super.key, required this.controller});

  @override
  State<TrackerScreen> createState() => _TrackerScreenState();
}

class _TrackerScreenState extends State<TrackerScreen> {
  AppController get controller => widget.controller;

  Future<void> _exportBackup(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('ব্যাকআপ ফাইল'),
        content: const Text(
            'এই ফাইলে আপনার আবেদনের User ID ও Password থাকবে। '
            'ফাইলটা নিজের Google Drive বা নিরাপদ জায়গায় রাখুন, '
            'অন্য কাউকে পাঠাবেন না। অ্যাপ আনইনস্টল হলেও এই ফাইল '
            'থেকে সব ফেরত আনা যাবে।'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('বাতিল')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('ব্যাকআপ নিন')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      final file = await controller.exportBackup();
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path)],
        subject: 'Job Hub ব্যাকআপ',
      ));
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('ব্যাকআপ হয়নি: $e')));
      }
    }
  }

  Future<void> _importBackup(BuildContext context) async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.any);
    final path = picked?.files.single.path;
    if (path == null || !context.mounted) return;
    try {
      final r = await controller.importBackup(File(path));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'ব্যাকআপ ফিরেছে ✅ আবেদন ${r.applications}টি, প্রোফাইল ${r.profiles}টি')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('ফেরত আনা যায়নি: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('ট্র্যাকার'),
          actions: [
            PopupMenuButton<String>(
              icon: const Icon(Icons.backup_outlined),
              tooltip: 'ব্যাকআপ',
              onSelected: (v) {
                if (v == 'export') _exportBackup(context);
                if (v == 'import') _importBackup(context);
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'export',
                  child: ListTile(
                    leading: Icon(Icons.upload_file_outlined),
                    title: Text('ব্যাকআপ নিন (ফাইল সেভ/শেয়ার)'),
                  ),
                ),
                PopupMenuItem(
                  value: 'import',
                  child: ListTile(
                    leading: Icon(Icons.download_outlined),
                    title: Text('ব্যাকআপ ফেরত আনুন'),
                  ),
                ),
              ],
            ),
          ],
          bottom: const TabBar(
            isScrollable: false,
            tabAlignment: TabAlignment.fill,
            labelPadding: EdgeInsets.zero,
            labelStyle: TextStyle(fontSize: 12.5),
            tabs: [
              Tab(icon: Icon(Icons.assignment_outlined), text: 'আমার আবেদন'),
              Tab(icon: Icon(Icons.badge_outlined), text: 'অ্যাডমিট কার্ড'),
              Tab(icon: Icon(Icons.emoji_events_outlined), text: 'রেজাল্ট'),
              Tab(icon: Icon(Icons.campaign_outlined), text: 'পরীক্ষার নোটিশ'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _ApplicationsTab(controller: controller),
            _AdmitTab(controller: controller),
            const _NoticeTab(category: 'result'),
            const _NoticeTab(category: 'exam'),
          ],
        ),
      ),
    );
  }
}

/// আবেদন করা পদ (অ্যাপে বা হাতে যোগ করা) এক জায়গায়।
class _AppliedRow {
  final String id;
  final String org;
  final String post;
  final String applyUrl;
  final DateTime? deadline;
  final Map<String, dynamic>? payment;
  final bool manual;
  const _AppliedRow({
    required this.id,
    required this.org,
    required this.post,
    required this.applyUrl,
    required this.deadline,
    required this.payment,
    required this.manual,
  });
}

List<_AppliedRow> _appliedRows(AppController controller) {
  final rows = <_AppliedRow>[];
  final seen = <String>{};
  for (final circular in controller.circulars) {
    for (final designation in circular.designations) {
      if (controller.isApplied(designation.id)) {
        seen.add(designation.id);
        rows.add(_AppliedRow(
          id: designation.id,
          org: circular.org,
          post: designation.title,
          applyUrl: designation.applyUrl,
          deadline: circular.deadline,
          payment: controller.paymentOf(designation.id),
          manual: false,
        ));
      }
    }
  }
  // সার্কুলার তালিকা থেকে সরে গেলেও (মেয়াদ শেষ/Teletalk থেকে উধাও)
  // আবেদন হারাবে না — সেভ করা পেমেন্ট রেকর্ডের snapshot থেকে ফেরত আসবে।
  for (final entry in controller.payments.entries) {
    if (seen.contains(entry.key)) continue;
    final p = entry.value;
    final hasApplication = controller.isApplied(entry.key) ||
        (p['userId']?.toString().isNotEmpty ?? false);
    if (!hasApplication) continue;
    seen.add(entry.key);
    rows.add(_AppliedRow(
      id: entry.key,
      org: p['org']?.toString() ?? 'প্রতিষ্ঠান',
      post: p['post']?.toString() ?? 'আবেদন করা পদ',
      applyUrl: p['applyUrl']?.toString() ?? '',
      deadline: DateTime.tryParse(p['deadline']?.toString() ?? ''),
      payment: p,
      manual: false,
    ));
  }
  // snapshot ছাড়া শুধু Applied চিহ্ন থাকলেও সারি দেখাবে, হারাবে না।
  for (final id in controller.applied) {
    if (seen.contains(id)) continue;
    seen.add(id);
    rows.add(_AppliedRow(
      id: id,
      org: 'প্রতিষ্ঠান',
      post: 'আবেদন করা পদ',
      applyUrl: '',
      deadline: null,
      payment: controller.paymentOf(id),
      manual: false,
    ));
  }
  for (final item in controller.manualApplications) {
    rows.add(_AppliedRow(
      id: item['id']?.toString() ?? '',
      org: item['org']?.toString() ?? '',
      post: item['post']?.toString() ?? '',
      applyUrl: item['applyUrl']?.toString() ?? '',
      deadline: null,
      payment: item,
      manual: true,
    ));
  }
  rows.sort((a, b) => a.org.compareTo(b.org));
  return rows;
}

void _openAdmit(BuildContext context, AppController controller,
    _AppliedRow row,
    {bool appliedForm = false}) {
  Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => AdmitScreen(
      org: row.org,
      post: row.post,
      applyUrl: row.applyUrl,
      userId: row.payment?['userId']?.toString(),
      password: row.payment?['password']?.toString(),
      appliedForm: appliedForm,
      // ফি বাকি থাকলে Applied Form পেজেই পেমেন্টের অপশন আসবে।
      controller: controller,
      designationId: row.id,
      manual: row.manual,
      paid: row.payment?['paid'] == true,
      keyword: row.payment?['keyword']?.toString(),
      feeDeadline: row.payment?['feeDeadline']?.toString(),
    ),
  ));
}


/// আবেদনের সাথে সেভ করা সার্কুলারের তথ্য: কোন পদে কতজন,
/// পুরো সার্কুলারের সব পদ — পরে মনে রাখতে হবে না, দেখলেই হবে।
class _CircularInfo extends StatelessWidget {
  final _AppliedRow row;
  final AppController controller;
  const _CircularInfo({required this.row, required this.controller});

  /// Home-এর একই পথে PDF খোলে: সার্কুলার তালিকায় থাকলে সব পদের
  /// primaryId, না থাকলে সেভ করা snapshot-এর primaryId; শেষ ভরসা
  /// detailsUrl (ওয়েবপেজ হলে ব্রাউজারে, সরাসরি PDF পর্দায় নয়)।
  Future<void> _openPdf(BuildContext context) async {
    final ids = <int>[];
    for (final circular in controller.circulars) {
      if (circular.designations.any((d) => d.id == row.id)) {
        ids.addAll(circular.designations.map((d) => d.primaryId));
        break;
      }
    }
    if (ids.isEmpty) {
      final saved = (row.payment?['primaryId'] as num?)?.toInt() ?? 0;
      if (saved != 0) ids.add(saved);
    }
    await openCircularPdf(
      context,
      title: row.org,
      primaryIds: ids,
      fetchAdvertisementUrl: controller.teletalk.fetchAdvertisementUrl,
      fetchMajorityAdvertisementUrl:
          controller.teletalk.fetchMajorityAdvertisementUrl,
      fallbackUrl: row.payment?['detailsUrl']?.toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final payment = row.payment;
    final posts = payment?['circularPosts'];
    final vacancy = payment?['vacancy'];
    final totalVacancy = payment?['totalVacancy'];
    final detailsUrl = payment?['detailsUrl']?.toString() ?? '';
    if (posts is! List || posts.isEmpty) {
      return const SizedBox.shrink();
    }
    final lines = <String>[
      if (vacancy is num && vacancy > 0)
        'এই পদে পদসংখ্যা: ${bnNum(vacancy.toInt())}টি',
      'সার্কুলারে মোট ${bnNum(posts.length)}টি পদ'
          '${totalVacancy is num && totalVacancy > 0 ? ', মোট পদসংখ্যা ${bnNum(totalVacancy.toInt())}টি' : ''}',
      for (final post in posts)
        if (post is Map)
          '• ${post['title'] ?? ''}'
              '${post['vacancy'] is num && (post['vacancy'] as num) > 0 ? ' (${bnNum((post['vacancy'] as num).toInt())}টি)' : ''}',
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8),
        leading: const Icon(Icons.description_outlined),
        title: const Text('সার্কুলারের তথ্য'),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text(lines.join('\n')),
          ),
          if (detailsUrl.isNotEmpty || row.payment?['primaryId'] != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _openPdf(context),
                icon: const Icon(Icons.picture_as_pdf),
                label: const Text('Circular PDF দেখুন'),
              ),
            ),
        ],
      ),
    );
  }
}

class _ApplicationsTab extends StatelessWidget {
  final AppController controller;
  const _ApplicationsTab({required this.controller});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final rows = _appliedRows(controller);
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.track_changes),
                title: Text('আবেদন করা হয়েছে: ${bnNum(rows.length)}টি পদে'),
                subtitle: const Text(
                    'আগে আবেদন করে থাকলে হাতে যোগ করুন — অ্যাডমিট এলে জানিয়ে দেওয়া হবে।'),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () => _showAddManual(context),
              icon: const Icon(Icons.add),
              label: const Text('হাতে আবেদন যোগ করুন'),
              style:
                  FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            ),
            const SizedBox(height: 8),
            if (rows.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'এখনো কোনো আবেদন ট্র্যাক করা হয়নি। হোম থেকে Apply করুন, '
                    'অথবা আগের আবেদন হাতে যোগ করুন।',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              for (final row in rows)
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        title: Text(row.post),
                        subtitle: Text([
                          row.org,
                          if (row.deadline != null)
                            'শেষ তারিখ: ${bnDate(row.deadline)}',
                          if (row.payment?['userId'] != null)
                            'User ID: ${row.payment!['userId']}',
                          if (row.payment?['password'] != null)
                            'Password: ${row.payment!['password']}',
                          if (row.manual) 'হাতে যোগ করা',
                          row.payment?['paid'] == true
                              ? 'Paid ✓ ফি দেওয়া হয়েছে'
                              : 'Unpaid — ফি এখনো দেওয়া হয়নি, সময় থাকতে দিয়ে দিন।',
                        ].join('\n')),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          tooltip: 'ট্র্যাকার থেকে সরান',
                          onPressed: () async {
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (dialogContext) => AlertDialog(
                                title: const Text('ট্র্যাকার থেকে সরাবেন?'),
                                content: Text(
                                    '${row.org} — ${row.post}\nUser ID/Passwordসহ রেকর্ড মুছে যাবে।'),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(dialogContext, false),
                                    child: const Text('বাতিল'),
                                  ),
                                  FilledButton(
                                    onPressed: () =>
                                        Navigator.pop(dialogContext, true),
                                    child: const Text('সরান'),
                                  ),
                                ],
                              ),
                            );
                            if (ok != true) return;
                            if (row.manual) {
                              await controller.deleteManualApplication(row.id);
                            } else {
                              await controller.removeTrackerEntry(row.id);
                            }
                          },
                        ),
                      ),
                      _CircularInfo(row: row, controller: controller),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () => _openAdmit(context, controller, row,
                                        appliedForm: true),
                                    icon: const Icon(Icons.description_outlined),
                                    label: const Text('Applied Form'),
                                    style: OutlinedButton.styleFrom(
                                        minimumSize:
                                            const Size.fromHeight(46)),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: FilledButton.icon(
                                    onPressed: () =>
                                        _openAdmit(context, controller, row),
                                    icon: const Icon(Icons.badge),
                                    label: const Text('অ্যাডমিট কার্ড'),
                                    style: FilledButton.styleFrom(
                                        minimumSize:
                                            const Size.fromHeight(46)),
                                  ),
                                ),
                              ],
                            ),
                            if (row.payment?['paid'] != true) ...[
                              const SizedBox(height: 8),
                              TextButton.icon(
                                onPressed: () async {
                                  if (row.manual) {
                                    await controller
                                        .markManualPaid(row.id);
                                  } else {
                                    await controller.savePayment(row.id, {
                                      ...?row.payment,
                                      'paid': true,
                                    });
                                  }
                                },
                                icon: const Icon(Icons.check_circle_outline),
                                label:
                                    const Text('পেমেন্ট হয়ে গেছে'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        );
      },
    );
  }

  Future<void> _showAddManual(BuildContext context) async {
    final orgController = TextEditingController();
    final postController = TextEditingController();
    final urlController = TextEditingController();
    final userIdController = TextEditingController();
    final passwordController = TextEditingController();
    final circulars = controller.circulars;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('হাতে আবেদন যোগ করুন'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (circulars.isNotEmpty)
                DropdownButtonFormField<Circular>(
                  isExpanded: true,
                  decoration:
                      const InputDecoration(labelText: 'প্রতিষ্ঠান বেছে নিন'),
                  items: [
                    for (final c in circulars)
                      DropdownMenuItem(
                        value: c,
                        child: Text(c.org, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (c) {
                    if (c == null) return;
                    orgController.text = c.org;
                    if (c.designations.isNotEmpty) {
                      urlController.text = c.designations.first.applyUrl;
                    }
                  },
                ),
              TextField(
                controller: orgController,
                decoration: const InputDecoration(labelText: 'প্রতিষ্ঠানের নাম'),
              ),
              TextField(
                controller: postController,
                decoration: const InputDecoration(labelText: 'পদের নাম'),
              ),
              TextField(
                controller: urlController,
                decoration: const InputDecoration(
                  labelText: 'আবেদনের ওয়েবসাইট (Teletalk লিংক)',
                  hintText: 'যেমন: https://acc.teletalk.com.bd/',
                ),
              ),
              TextField(
                controller: userIdController,
                decoration: const InputDecoration(labelText: 'User ID'),
              ),
              TextField(
                controller: passwordController,
                decoration: const InputDecoration(labelText: 'Password'),
              ),
              const SizedBox(height: 8),
              const Text(
                'User ID/Password ফোনেই থাকবে। অ্যাডমিট প্রকাশ হলে '
                'নোটিফিকেশন আসবে।',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('বাতিল'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('যোগ করুন'),
          ),
        ],
      ),
    );
    if (saved != true) return;
    final org = orgController.text.trim();
    final post = postController.text.trim();
    if (org.isEmpty || post.isEmpty) return;
    await controller.addManualApplication({
      'id': 'manual_${DateTime.now().millisecondsSinceEpoch}',
      'org': org,
      'post': post,
      'applyUrl': urlController.text.trim(),
      'userId': userIdController.text.trim(),
      'password': passwordController.text.trim(),
    });
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('আবেদন যোগ হয়েছে ✅')),
      );
    }
  }
}

class _AdmitTab extends StatelessWidget {
  final AppController controller;
  const _AdmitTab({required this.controller});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final rows = _appliedRows(controller);
        if (rows.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'আবেদন করা পদ থাকলে এখানে অ্যাডমিট প্রকাশ হয়েছে কিনা '
                'দেখা যাবে। আগের আবেদন "আমার আবেদন" ট্যাব থেকে হাতে যোগ করুন।',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            for (final row in rows)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.badge_outlined),
                  title: Text(row.post),
                  subtitle: FutureBuilder<bool>(
                    future: AdmitCheckService.isAdmitPublished(row.applyUrl),
                    builder: (context, snapshot) {
                      final status = snapshot.connectionState !=
                              ConnectionState.done
                          ? 'যাচাই করা হচ্ছে…'
                          : snapshot.data == true
                              ? 'অ্যাডমিট কার্ড পাওয়া যাচ্ছে ✅'
                              : 'এখনো প্রকাশ হয়নি';
                      return Text('${row.org}\n$status');
                    },
                  ),
                  trailing: FilledButton(
                    onPressed: () =>
                                        _openAdmit(context, controller, row),
                    child: const Text('অ্যাডমিট'),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// রেজাল্ট / পরীক্ষার নোটিশ তালিকা — আজ ও গত দুই দিন, তারিখ অনুযায়ী গ্রুপ।
class _NoticeTab extends StatefulWidget {
  final String category; // result | exam
  const _NoticeTab({required this.category});

  @override
  State<_NoticeTab> createState() => _NoticeTabState();
}

class _NoticeTabState extends State<_NoticeTab> {
  late Future<List<NoticeItem>> _future;

  @override
  void initState() {
    super.initState();
    _future = NoticeService().fetchRecent();
  }

  Future<void> _refresh() async {
    setState(() => _future = NoticeService().fetchRecent());
    await _future;
  }

  String _dayLabel(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(date.year, date.month, date.day);
    final diff = today.difference(day).inDays;
    if (diff <= 0) return 'আজ';
    if (diff == 1) return 'গতকাল';
    if (diff == 2) return 'তার আগের দিন';
    return bnDate(date);
  }

  @override
  Widget build(BuildContext context) {
    final isResult = widget.category == 'result';
    return RefreshIndicator(
      onRefresh: _refresh,
      child: FutureBuilder<List<NoticeItem>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = (snapshot.data ?? const <NoticeItem>[])
              .where((e) =>
                  isResult
                      ? e.category == 'result'
                      : e.category == 'exam' || e.category == 'admit')
              .toList();
          if (items.isEmpty) {
            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const SizedBox(height: 80),
                Icon(
                  isResult
                      ? Icons.emoji_events_outlined
                      : Icons.campaign_outlined,
                  size: 56,
                ),
                const SizedBox(height: 16),
                Text(
                  isResult
                      ? 'গত তিন দিনে নতুন রেজাল্ট পাওয়া যায়নি। '
                          'নিচে টেনে আবার যাচাই করুন।'
                      : 'গত তিন দিনে নতুন পরীক্ষার নোটিশ পাওয়া যায়নি। '
                          'নিচে টেনে আবার যাচাই করুন।',
                  textAlign: TextAlign.center,
                ),
              ],
            );
          }
          final children = <Widget>[];
          String? lastDay;
          for (final item in items) {
            final label = _dayLabel(item.date);
            if (label != lastDay) {
              lastDay = label;
              children.add(Padding(
                padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
                child: Text(
                  '$label — ${bnDate(item.date)}',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ));
            }
            children.add(Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    if (item.org.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(item.org),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      '${bnDate(item.date)} · সূত্র: ${item.source}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        if (item.pdfUrl != null)
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => ResultPdfScreen(
                                    title: item.org.isNotEmpty
                                        ? item.org
                                        : 'রেজাল্ট পিডিএফ',
                                    url: item.pdfUrl!,
                                  ),
                                ),
                              ),
                              icon: const Icon(Icons.picture_as_pdf),
                              label: Text(
                                  isResult ? 'রেজাল্ট পিডিএফ ও রোল খুঁজুন' : 'পিডিএফ দেখুন'),
                            ),
                          ),
                        if (item.pdfUrl != null) const SizedBox(width: 8),
                        OutlinedButton.icon(
                          onPressed: () => openExternal(
                            context,
                            item.pageUrl,
                            failMessage:
                                'অফিসিয়াল পেজ খোলা যায়নি। ব্রাউজার আছে কিনা দেখুন।',
                          ),
                          icon: const Icon(Icons.open_in_browser),
                          label: const Text('অফিসিয়াল পেজ'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ));
          }
          return ListView(
            padding: const EdgeInsets.all(12),
            children: children,
          );
        },
      ),
    );
  }
}
