import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:share_plus/share_plus.dart';

import '../app_controller.dart';
import '../models/models.dart';
import '../services/autofill_status_service.dart';
import '../services/background_tasks.dart';
import '../services/backup_service.dart';
import '../services/notification_service.dart';
import '../services/teletalk_service.dart';
import '../services/theme_settings.dart';
import '../services/update_service.dart';
import '../utils/open_external.dart';
import '../utils/org_aliases.dart';
import 'apply_filler_screen.dart';
import 'pdf_screen.dart';

/// AdMob banner (আসল Banner ID বসানো হয়েছে)।
class AdBanner extends StatefulWidget {
  const AdBanner({super.key});

  @override
  State<AdBanner> createState() => _AdBannerState();
}

class _AdBannerState extends State<AdBanner> {
  BannerAd? _ad;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    // App শুরুর পর্দা ads init-এর জন্য আটকায় না; banner নিজে
    // init শেষ হলে load হয় (initialize একাধিকবার ডাকা নিরাপদ)।
    MobileAds.instance.initialize().then((_) {
      if (mounted) _loadAd();
    }).catchError((_) {
      if (mounted) _loadAd();
    });
  }

  void _loadAd() {
    _ad = BannerAd(
      adUnitId: 'ca-app-pub-7005895250293542/7292095134',
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) {
          if (mounted) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, _) => ad.dispose(),
      ),
    )..load();
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loaded && _ad != null) {
      return SizedBox(
        width: _ad!.size.width.toDouble(),
        height: _ad!.size.height.toDouble(),
        child: AdWidget(ad: _ad!),
      );
    }
    // AdMob accidental-click নীতি: ad load হওয়ার সময় layout
    // যেন লাফ না দেয়, banner-এর জায়গা (320x50) আগে থেকেই
    // ধরে রাখা হয়। কোনো লেখা/box দেখানো হয় না।
    return const SizedBox(width: 320, height: 50);
  }
}

class HomeScreen extends StatefulWidget {
  final AppController controller;
  final VoidCallback onOpenProfile;
  const HomeScreen({
    super.key,
    required this.controller,
    required this.onOpenProfile,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 1; // 1 = সব সার্কুলার (প্রথমে), 0 = আপনার জন্য
  String _query = '';

  /// Typing lag fix: প্রতি অক্ষরে search না চালিয়ে, টাইপ থামার
  /// ৩০০ মিলিসেকেন্ড পর একবার search চলে। অক্ষর বসা আটকায় না।
  Timer? _searchDebounce;

  /// PDF খোঁজা চললে বাটন বন্ধ থাকে — বারবার চাপে কাজ জমে না।
  bool _openingPdf = false;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }

  List<Circular> _base() {
    final c = widget.controller;
    return _tab == 0
        ? TeletalkService.personalized(c.circulars, c.defaultProfile)
        : _tab == 2
            ? c.circulars.where((x) => c.isSavedCircular(x.id)).toList()
            : c.circulars;
  }

  bool get _searching => _query.trim().isNotEmpty;

  /// পদে মিলে যাওয়া ফল: প্রতিটা পদ আলাদা কার্ডে আসবে।
  List<(Circular, Designation)> _postMatches(List<Circular> base) {
    if (!_searching) return const [];
    final out = <(Circular, Designation)>[];
    for (final circular in base) {
      for (final d in circular.designations) {
        if (matchesSearchAuto('${d.titleBn} ${d.titleEn}', _query)) {
          out.add((circular, d));
        }
      }
    }
    return out;
  }

  /// প্রতিষ্ঠানে মিলে যাওয়া ফল: আগের প্রতিষ্ঠান-কার্ডে আসবে।
  List<Circular> _orgMatches(List<Circular> base) {
    if (!_searching) return base;
    return base
        .where((circular) => matchesSearchAuto(
            '${circular.orgName} ${circular.orgNameBn}', _query))
        .toList();
  }

  // হোমে ডিফল্ট প্রোফাইলের নিজের ছবিই দেখাবে — অন্য
  // প্রোফাইলে ছবি বদলালে এখানে বদলাবে না।
  String? _defaultPhotoPath() {
    final path = widget.controller.defaultProfile.photoPath;
    return path.isEmpty ? null : path;
  }

  Future<void> _openPdf(Circular circular) async {
    if (_openingPdf) return;
    setState(() => _openingPdf = true);
    try {
      await openCircularPdf(
        context,
        title: circular.org,
        primaryIds: [for (final d in circular.designations) d.primaryId],
        fetchAdvertisementUrl: widget.controller.teletalk.fetchAdvertisementUrl,
        fetchMajorityAdvertisementUrl:
            widget.controller.teletalk.fetchMajorityAdvertisementUrl,
        fallbackUrl: circular.designations.isNotEmpty
            ? circular.designations.first.detailsUrl
            : null,
      );
    } finally {
      if (mounted) setState(() => _openingPdf = false);
    }
  }

  /// পদটি প্রোফাইলের টার্গেট পদবীর সাথে মেলে কিনা (শুধু পদের নামে)।
  /// মিললে টার্গেটের ক্রম (০, ১), না মিললে বড় সংখ্যা।
  int _targetRank(Designation d) {
    final targets = widget.controller.defaultProfile.targets;
    final hay = '${d.titleBn} ${d.titleEn}'.toLowerCase();
    // সাঁট-মুদ্রাক্ষরিক আলাদা দক্ষতা — কম্পিউটার অপারেটর টার্গেট
    // থাকলেও এই পদ টার্গেটের সাথে মিলবে না।
    final isSteno = hay.contains('সাঁট') ||
        hay.contains('সাট-') ||
        hay.contains('steno') ||
        hay.contains('শীটলিপি') ||
        hay.contains('সাঁটলিপি');
    for (var i = 0; i < targets.length; i++) {
      if (isSteno && !targets[i].contains('সাঁট')) continue;
      final keywords = ApplicantProfile.targetKeywords[targets[i]] ??
          [targets[i].toLowerCase()];
      for (final k in keywords) {
        if (hay.contains(k.toLowerCase())) return i;
      }
    }
    return 999;
  }

  /// হাতে যোগ করা আবেদনের সাথে প্রতিষ্ঠান মেলে কিনা।
  bool _manualMatches(Circular circular, {Designation? d}) {
    String norm(String x) => x
        .toLowerCase()
        .replaceAll(RegExp(r'\(.*?\)'), '')
        .replaceAll(RegExp(r'[^a-z0-9\u0980-\u09FF]'), '');
    final org = norm('${circular.orgName} ${circular.orgNameBn}');
    for (final m in widget.controller.manualApplications) {
      final mOrg = norm(m['org']?.toString() ?? '');
      if (mOrg.length < 4 || org.isEmpty) continue;
      final orgMatch = org.contains(mOrg) || mOrg.contains(org);
      if (!orgMatch) continue;
      if (d == null) return true;
      final mPost = norm(m['post']?.toString() ?? '');
      final post = norm('${d.titleBn} ${d.titleEn}');
      if (mPost.isEmpty || post.contains(mPost) || mPost.contains(post)) {
        return true;
      }
    }
    return false;
  }

  bool _isAppliedDesignation(Circular circular, Designation d) =>
      widget.controller.isApplied(d.id) ||
      _manualMatches(circular, d: d);

  /// এই সার্কুলারের কোনো পদে ইতিমধ্যে আবেদন করা হয়েছে কিনা (ট্র্যাকারে আছে)।
  bool _isAppliedCircular(Circular circular) =>
      circular.designations.any((d) => widget.controller.isApplied(d.id)) ||
      _manualMatches(circular);

  /// DC / বিভাগীয় কমিশনার / Tax Zone এবং অন্য জেলার স্থানীয়
  /// সার্কুলার — নিজের জেলা না মিললে সবার একদম নিচে (আবেদন
  /// করাগুলোরও নিচে), শেষ দিন হলেও। লুকানো নয়, শুধু নিচে।
  /// নিজের জেলা + সারা দেশের সার্কুলার আগে, নিজেদের মধ্যে
  /// আগের ক্রমই থাকে।
  int _districtRank(Circular c) {
    final profile = widget.controller.defaultProfile;
    return (TeletalkService.districtEligible(c, profile) == false ||
            TeletalkService.isOtherDistrictLocal(c, profile))
        ? 2
        : 0;
  }

  /// আবেদন করা সার্কুলার নিচে, জেলা/বিভাগ না-মেলাগুলো একদম নিচে।
  List<Circular> _appliedLast(List<Circular> list) {
    int rank(Circular c) =>
        _districtRank(c) + (_isAppliedCircular(c) ? 1 : 0);
    final indexed = list.asMap().entries.toList()
      ..sort((a, b) {
        final r = rank(a.value).compareTo(rank(b.value));
        return r != 0 ? r : a.key.compareTo(b.key);
      });
    return indexed.map((e) => e.value).toList();
  }

  List<(Circular, Designation)> _appliedPostsLast(
      List<(Circular, Designation)> list) {
    int rank((Circular, Designation) e) =>
        _districtRank(e.$1) +
        (_isAppliedDesignation(e.$1, e.$2) ? 1 : 0);
    final indexed = list.asMap().entries.toList()
      ..sort((a, b) {
        final r = rank(a.value).compareTo(rank(b.value));
        return r != 0 ? r : a.key.compareTo(b.key);
      });
    return indexed.map((e) => e.value).toList();
  }

  String _vacancySuffix(Designation d) =>
      (d.vacancy != null && d.vacancy! > 0)
          ? ' (${bnNum(d.vacancy)}টি)'
          : '';

  Widget _appliedBadge() => Chip(
        avatar: const Icon(Icons.check_circle, size: 16),
        label: const Text('আবেদন করা হয়েছে'),
        visualDensity: VisualDensity.compact,
        backgroundColor: Colors.green.withValues(alpha: 0.15),
      );

  /// DC অফিস / ট্যাক্স জোন হলে জেলা-সতর্কতা; নইলে ফাঁকা।
  Widget _districtWarning(Circular circular) {
    final eligible = TeletalkService.eligibleDistricts(circular);
    if (eligible == null) return const SizedBox.shrink();
    // বিভাগের তালিকা লম্বা হলে সব নাম না লিখে সংখ্যা দেখাই।
    final names = eligible.length > 4
        ? 'নিজ বিভাগের ${bnNum(eligible.length)}টি'
        : eligible.map((d) => TeletalkService.districtBn[d] ?? d).join(', ');
    final profile = widget.controller.defaultProfile;
    final ok = TeletalkService.districtEligible(circular, profile);
    final String text;
    final Color color;
    final IconData icon;
    if (ok == false) {
      text = 'শুধু $names জেলার স্থায়ী বাসিন্দাদের জন্য — '
          'আপনার স্থায়ী জেলা এর মধ্যে নেই';
      color = Colors.orange;
      icon = Icons.warning_amber;
    } else if (ok == true) {
      text = 'শুধু $names জেলার স্থায়ী বাসিন্দাদের জন্য — আপনার জেলা মিলেছে';
      color = Colors.green;
      icon = Icons.verified_user_outlined;
    } else {
      text = 'শুধু $names জেলার স্থায়ী বাসিন্দাদের জন্য — '
          'আবেদনের আগে সার্কুলার PDF-এ জেলার তালিকা দেখুন';
      color = Colors.orange;
      icon = Icons.warning_amber;
    }
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }


  /// কার্ডের উপরে ডানদিকে সেভ + শেয়ার বোতাম (মালিকের নির্দেশ:
  /// শেষ তারিখের জায়গায় এই দুটো, তারিখ তার নিচে)।
  Widget _saveShareButtons(Circular circular) {
    final saved = widget.controller.isSavedCircular(circular.id);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: saved ? 'সেভ করা আছে' : 'সেভ করুন',
          icon: Icon(saved ? Icons.bookmark : Icons.bookmark_border),
          onPressed: () =>
              widget.controller.setSavedCircular(circular.id, !saved),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: 'শেয়ার করুন',
          icon: const Icon(Icons.share),
          onPressed: () => _shareCircular(circular),
        ),
      ],
    );
  }

  /// সেভ/শেয়ারের নিচে শেষ তারিখ + বাকি দিন এক লাইনে।
  Widget _deadlineLine(Circular circular) {
    final theme = Theme.of(context);
    final days = circular.daysLeft;
    if (circular.deadline == null && days == null) {
      return const SizedBox.shrink();
    }
    final parts = <String>[
      if (days != null)
        days < 0
            ? 'মেয়াদ শেষ'
            : days == 0
                ? 'আজই শেষ দিন'
                : 'আর ${bnNum(days)} দিন বাকি',
      if (circular.deadline != null)
        'শেষ তারিখ: ${bnDate(circular.deadline)}',
    ];
    return Align(
      alignment: Alignment.centerRight,
      child: Text(
        parts.join(' • '),
        style: theme.textTheme.bodySmall?.copyWith(
          fontWeight: FontWeight.w600,
          color: (days != null && days <= 2)
              ? theme.colorScheme.error
              : theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _circularCard(Circular circular) {
    final theme = Theme.of(context);
    // টার্গেট পদবী সবার উপরে, তারপর বাকিগুলো আগের ক্রমে —
    // যাতে কার্ড দেখেই বোঝা যায় ভেতরে নিজের পদ আছে কিনা।
    final indexed = circular.designations.asMap().entries.toList()
      ..sort((a, b) {
        final r = _targetRank(a.value).compareTo(_targetRank(b.value));
        return r != 0 ? r : a.key.compareTo(b.key);
      });
    final ordered = indexed.map((e) => e.value).toList();
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    circular.org,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                _saveShareButtons(circular),
              ],
            ),
            _deadlineLine(circular),
            if (_isAppliedCircular(circular)) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: _appliedBadge(),
              ),
            ],
            _districtWarning(circular),
            const SizedBox(height: 6),
            for (final d in ordered.take(3))
              Text(
                '${_targetRank(d) < 999 ? '★' : '•'} ${d.title}${_vacancySuffix(d)}',
                style: _targetRank(d) < 999
                    ? theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.primary,
                      )
                    : theme.textTheme.bodyMedium,
              ),
            if (ordered.length > 3)
              Text(
                'আরো ${bnNum(ordered.length - 3)}টি পদ…',
                style: theme.textTheme.bodySmall,
              ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ApplyFillerScreen(
                          controller: widget.controller,
                          circular: circular,
                          designation: circular.designations.first,
                          url: ApplyFillerScreen.postsUrl(circular),
                          autoSelectPost: false,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.send),
                    label: const Text('Apply'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _openingPdf ? null : () => _openPdf(circular),
                    icon: const Icon(Icons.picture_as_pdf),
                    label: Text(_openingPdf ? 'খোঁজা হচ্ছে…' : 'Circular PDF'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// সার্চে পদ মিললে পদের নিজের কার্ড: পদ বড় করে উপরে,
  /// Apply চাপলে ওই পদ বেছে সরাসরি ফর্মে (v54 অটো-বাছাই)।
  Widget _postCard(Circular circular, Designation d) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${d.title}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                _saveShareButtons(circular),
              ],
            ),
            _deadlineLine(circular),
            if (d.titleEn.isNotEmpty && d.titleEn != d.title)
              Text(d.titleEn, style: theme.textTheme.bodySmall),
            const SizedBox(height: 4),
            Text(circular.org, style: theme.textTheme.bodyMedium),
            if (d.vacancy != null && d.vacancy! > 0)
              Text(
                'পদসংখ্যা: ${bnNum(d.vacancy)}টি',
                style: theme.textTheme.bodySmall,
              ),
            if (_isAppliedDesignation(circular, d)) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: _appliedBadge(),
              ),
            ],
            _districtWarning(circular),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ApplyFillerScreen(
                          controller: widget.controller,
                          circular: circular,
                          designation: d,
                          url: ApplyFillerScreen.postsUrl(circular, d),
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.send),
                    label: const Text('Apply'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _openingPdf ? null : () => _openPdf(circular),
                    icon: const Icon(Icons.picture_as_pdf),
                    label: Text(_openingPdf ? 'খোঁজা হচ্ছে…' : 'Circular PDF'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _shareCircular(Circular circular) async {
    final posts = circular.designations
        .map((d) => '• ${d.title}${_vacancySuffix(d)}')
        .join('\n');
    final text = '${circular.org}\n$posts'
        '${circular.deadline == null ? '' : '\nশেষ তারিখ: ${bnDate(circular.deadline)}'}'
        '\n\nJob Hub অ্যাপে খুলুন: jobhub://circular/${circular.id}'
        '\nJob Hub ডাউনলোড: https://github.com/hanif2626/chakri-hub/releases/latest';
    await SharePlus.instance.share(ShareParams(text: text));
  }

  void _openNotifications() {
    final c = widget.controller;
    final list = TeletalkService.personalized(c.circulars, c.defaultProfile);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Text(
                'আপনার জন্য সার্কুলার (${bnNum(list.length)}টি)',
                style: Theme.of(sheetContext)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: Text(
                    'এখনো আপনার লক্ষ্যের সাথে মিলে এমন সার্কুলার পাওয়া যায়নি। প্রোফাইলে লক্ষ্য পদ ঠিক করে রাখুন।'),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final circular = list[i];
                    return ListTile(
                      leading: const Icon(Icons.work_outline),
                      title: Text(circular.org),
                      subtitle: Text(
                        [
                          circular.designations
                              .take(2)
                              .map((d) => d.title)
                              .join(', '),
                          if (circular.deadline != null)
                            'শেষ তারিখ: ${bnDate(circular.deadline)}',
                        ].join('\n'),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ApplyFillerScreen(
                              controller: c,
                              circular: circular,
                              designation: circular.designations.first,
                              url: ApplyFillerScreen.postsUrl(circular),
                              autoSelectPost: false,
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }


  Future<void> _exportBackup() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('ব্যাকআপ ফাইল'),
        content: const Text(
            'এই ফাইলে আপনার আবেদনের User ID ও Password থাকবে। '
            'ফাইলটা নিজের Google Drive বা নিরাপদ জায়গায় রাখুন, '
            'অন্য কাউকে পাঠাবেন না।'),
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
    if (ok != true || !mounted) return;
    try {
      final file = await widget.controller.exportBackup();
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path)],
        subject: 'Job Hub ব্যাকআপ',
      ));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('ব্যাকআপ হয়নি: $e')));
      }
    }
  }

  Future<void> _importBackup() async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.any);
    final path = picked?.files.single.path;
    if (path == null || !mounted) return;
    try {
      final r = await widget.controller.importBackup(File(path));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'ব্যাকআপ ফিরেছে ✅ আবেদন ${r.applications}টি, প্রোফাইল ${r.profiles}টি')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('ফেরত আনা যায়নি: $e')));
      }
    }
  }

  Future<void> _openSettings() async {
    final store = widget.controller.store;
    var notif = await store.circularNotificationsEnabled();
    var autoFreq = await widget.controller.autoBackupFrequency();
    var lastAuto = await widget.controller.lastAutoBackupAt();
    var autoAttempt = await widget.controller.autoBackupAttempt();
    var driveEmail = await widget.controller.driveAccountEmail();
    var lastDrive = await widget.controller.lastDriveBackupAt();
    var driveAttempt = await widget.controller.driveBackupAttempt();
    var driveAuto = await widget.controller.driveAutoBackupEnabled();
    var driveInterval = await widget.controller.driveAutoBackupIntervalDays();
    var driveBusy = false;
    var lastBgCheck = await store.loadLastBackgroundCheckAt();
    // তারিখের সাথে সময়ও: প্রতিদিনের ব্যাকআপ হয়েছে কিনা
    // নিজে যাচাই করা যাবে।
    String fmtAt(DateTime d) =>
        '${bnDate(d)} ${bnNum(d.hour.toString().padLeft(2, '0'))}:'
        '${bnNum(d.minute.toString().padLeft(2, '0'))}';
    String attemptLine(({DateTime? at, String? result}) a) => a.at == null
        ? 'শেষ চেষ্টা: এখনো হয়নি'
        : 'শেষ চেষ্টা: ${fmtAt(a.at!)} — ${a.result ?? ''}';
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: SingleChildScrollView(
              child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'মেনু ও সেটিংস',
                  style: Theme.of(sheetContext)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 14),
                const Text('থিম'),
                const SizedBox(height: 6),
                ValueListenableBuilder<bool>(
                  valueListenable: ThemeSettings.dark,
                  builder: (_, dark, __) => SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(
                        value: false,
                        icon: Icon(Icons.light_mode),
                        label: Text('নরমাল'),
                      ),
                      ButtonSegment(
                        value: true,
                        icon: Icon(Icons.dark_mode),
                        label: Text('ডার্ক'),
                      ),
                    ],
                    selected: {dark},
                    onSelectionChanged: (s) => ThemeSettings.setDark(s.first),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('নতুন সার্কুলারের নোটিফিকেশন'),
                  subtitle: const Text('নতুন সার্কুলার এলে জানাবে'),
                  value: notif,
                  onChanged: (v) async {
                    setSheet(() => notif = v);
                    await store.setCircularNotificationsEnabled(v);
                  },
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 4),
                  child: Text(
                    lastBgCheck == null
                        ? 'শেষ background চেক: এখনো হয়নি'
                        : 'শেষ background চেক: ${bnDate(lastBgCheck)} '
                            '${bnNum(lastBgCheck!.hour.toString().padLeft(2, '0'))}:'
                            '${bnNum(lastBgCheck!.minute.toString().padLeft(2, '0'))}',
                    style: Theme.of(sheetContext).textTheme.bodySmall,
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.notifications_active_outlined),
                    label: const Text('পরীক্ষামূলক নোটিফিকেশন পাঠান'),
                    onPressed: () async {
                      try {
                        await NotificationService.showTest();
                        lastBgCheck =
                            await store.loadLastBackgroundCheckAt();
                        setSheet(() {});
                        if (sheetContext.mounted) {
                          ScaffoldMessenger.of(sheetContext).showSnackBar(
                              const SnackBar(
                                  content: Text(
                                      'নোটিফিকেশন পাঠানো হয়েছে — উপরে দেখুন ✅')));
                        }
                      } catch (e) {
                        if (sheetContext.mounted) {
                          ScaffoldMessenger.of(sheetContext).showSnackBar(
                              SnackBar(
                                  content:
                                      Text('নোটিফিকেশন পাঠানো যায়নি: $e')));
                        }
                      }
                    },
                  ),
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.auto_fix_high),
                  title: const Text('অটোফিল সেটিংস'),
                  subtitle: const Text(
                      'Chrome-এর জন্য ঐচ্ছিক; অ্যাপের ভেতরের পূরণই মূল পথ'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => AutofillStatusService.openSettings(),
                ),
                const SizedBox(height: 8),
                const Text('অটো ব্যাকআপ',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(
                  '${lastAuto == null ? 'সাইন-ইন লাগবে না — বাছা ব্যবধানে ফোনের ভেতরেই ব্যাকআপ ফাইল তৈরি হবে। এখনো অটো ব্যাকআপ হয়নি।' : 'সাইন-ইন লাগবে না — ফোনের ভেতরেই তৈরি হয়। শেষ সফল অটো ব্যাকআপ: ${fmtAt(lastAuto!)}'}'
                  '\n${attemptLine(autoAttempt)}',
                  style: Theme.of(sheetContext).textTheme.bodySmall,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final f in AutoBackupFrequency.values)
                      ChoiceChip(
                        label: Text(f.label),
                        selected: autoFreq == f,
                        onSelected: (_) async {
                          setSheet(() => autoFreq = f);
                          try {
                            await widget.controller
                                .setAutoBackupFrequency(f);
                            await registerAutoBackupTask(
                                settingsChanged: true);
                            lastAuto =
                                await widget.controller.lastAutoBackupAt();
                            autoAttempt = await widget.controller
                                .autoBackupAttempt();
                            setSheet(() {});
                            if (sheetContext.mounted) {
                              ScaffoldMessenger.of(sheetContext)
                                  .showSnackBar(SnackBar(
                                      content: Text(f.interval == null
                                          ? 'অটো ব্যাকআপ বন্ধ করা হয়েছে'
                                          : 'অটো ব্যাকআপ চালু: ${f.label} — '
                                              'প্রথম ব্যাকআপ হয়ে গেছে ✅')));
                            }
                          } catch (e) {
                            autoAttempt = await widget.controller
                                .autoBackupAttempt();
                            setSheet(() {});
                            if (sheetContext.mounted) {
                              ScaffoldMessenger.of(sheetContext)
                                  .showSnackBar(SnackBar(
                                      content:
                                          Text('অটো ব্যাকআপ চালু হয়নি: $e')));
                            }
                          }
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'খেয়াল রাখুন: এই ফাইল ফোনের ভেতরে থাকে, তাই ফোন '
                  'হারালে বা অ্যাপ মুছে ফেললে এটাও যাবে। ফোনের '
                  'Settings-এ Google backup চালু থাকলে Android নিজে '
                  'প্রায় প্রতিদিন Google অ্যাকাউন্টে ব্যাকআপ রাখে — '
                  'সেটার ব্যবধান অ্যাপ থেকে বদলানো যায় না।',
                  style: Theme.of(sheetContext).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                const Text('Google Drive ব্যাকআপ',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(
                  '${driveEmail == null ? 'আপনার সব তথ্য আপনার নিজের Google অ্যাকাউন্টেই থাকবে, আমাদের কোনো সার্ভারে যাবে না। ফোন বদলালে একই অ্যাকাউন্টে সব ফেরত আসবে।' : 'অ্যাকাউন্ট: $driveEmail\n${lastDrive == null ? 'এখনো Drive ব্যাকআপ হয়নি।' : 'শেষ সফল Drive ব্যাকআপ: ${fmtAt(lastDrive!)}'}'}'
                  '\n${attemptLine(driveAttempt)}',
                  style: Theme.of(sheetContext).textTheme.bodySmall,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: driveBusy
                          ? null
                          : () async {
                              setSheet(() => driveBusy = true);
                              try {
                                final at =
                                    await widget.controller.driveBackupNow();
                                driveEmail = await widget.controller
                                    .driveAccountEmail();
                                lastDrive = at;
                                if (sheetContext.mounted) {
                                  ScaffoldMessenger.of(sheetContext)
                                      .showSnackBar(const SnackBar(
                                          content: Text(
                                              'Google Drive-এ ব্যাকআপ হয়ে গেছে ✅')));
                                }
                              } catch (e) {
                                if (sheetContext.mounted) {
                                  ScaffoldMessenger.of(sheetContext)
                                      .showSnackBar(SnackBar(
                                          content: Text(
                                              'Drive ব্যাকআপ হয়নি: $e')));
                                }
                              } finally {
                                driveAttempt = await widget.controller
                                    .driveBackupAttempt();
                                setSheet(() => driveBusy = false);
                              }
                            },
                      icon: const Icon(Icons.cloud_upload_outlined),
                      label: Text(driveEmail == null
                          ? 'Google অ্যাকাউন্ট বেছে ব্যাকআপ করুন'
                          : 'এখনই ব্যাকআপ করুন'),
                    ),
                    OutlinedButton.icon(
                      onPressed: driveBusy
                          ? null
                          : () async {
                              setSheet(() => driveBusy = true);
                              try {
                                final r =
                                    await widget.controller.driveRestore();
                                driveEmail = await widget.controller
                                    .driveAccountEmail();
                                if (sheetContext.mounted) {
                                  ScaffoldMessenger.of(sheetContext)
                                      .showSnackBar(SnackBar(
                                          content: Text(
                                              'Drive থেকে ফিরেছে ✅ আবেদন ${r.applications}টি, প্রোফাইল ${r.profiles}টি')));
                                }
                              } catch (e) {
                                if (sheetContext.mounted) {
                                  ScaffoldMessenger.of(sheetContext)
                                      .showSnackBar(SnackBar(
                                          content: Text(
                                              'Drive থেকে ফেরত আনা যায়নি: $e')));
                                }
                              } finally {
                                setSheet(() => driveBusy = false);
                              }
                            },
                      icon: const Icon(Icons.cloud_download_outlined),
                      label: const Text('Drive থেকে ফেরত আনুন'),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Drive অটো ব্যাকাপ'),
                  subtitle: const Text(
                      'বাছা ব্যবধানে অ্যাপ খুললে ও অ্যাপ বন্ধ থাকলেও '
                      '(ইন্টারনেট থাকলে) নিজে নিজে ব্যাকাপ হবে'),
                  value: driveAuto,
                  onChanged: (v) async {
                    setSheet(() => driveAuto = v);
                    try {
                      await widget.controller.setDriveAutoBackupEnabled(v);
                      await registerDriveAutoBackupTask(
                          settingsChanged: true);
                    } catch (e) {
                      if (sheetContext.mounted) {
                        ScaffoldMessenger.of(sheetContext).showSnackBar(
                            SnackBar(
                                content: Text(
                                    'Drive অটো ব্যাকাপ নিবন্ধন হয়নি: $e')));
                      }
                    }
                    driveAttempt =
                        await widget.controller.driveBackupAttempt();
                    setSheet(() {});
                  },
                ),
                if (driveAuto)
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final (days, label) in [
                        (1, 'প্রতিদিন'),
                        (7, 'সাপ্তাহিক'),
                        (30, 'মাসিক'),
                      ])
                        ChoiceChip(
                          label: Text(label),
                          selected: driveInterval == days,
                          onSelected: (_) async {
                            setSheet(() => driveInterval = days);
                            try {
                              await widget.controller
                                  .setDriveAutoBackupIntervalDays(days);
                              await registerDriveAutoBackupTask(
                                  settingsChanged: true);
                            } catch (e) {
                              if (sheetContext.mounted) {
                                ScaffoldMessenger.of(sheetContext)
                                    .showSnackBar(SnackBar(
                                        content: Text(
                                            'Drive অটো ব্যাকাপ নিবন্ধন হয়নি: $e')));
                              }
                            }
                            driveAttempt = await widget.controller
                                .driveBackupAttempt();
                            setSheet(() {});
                          },
                        ),
                    ],
                  ),
                const SizedBox(height: 4),
                Text(
                  'অ্যাপ বন্ধ থাকা অবস্থায় ব্যাকআপের জন্য ফোনের '
                  'battery সাশ্রয়ে Job Hub-কে "No restrictions" ও '
                  'Autostart চালু রাখুন (Vivo: Settings → Apps → '
                  'Job Hub, অথবা iManager → Autostart manager)। '
                  'নইলে background ব্যাকআপ দেরি হতে পারে — তবে '
                  'অ্যাপ খুললেই due ব্যাকআপ হয়ে যাবে।',
                  style: Theme.of(sheetContext).textTheme.bodySmall,
                ),
                if (driveEmail != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: driveBusy
                          ? null
                          : () async {
                              await widget.controller.driveSignOut();
                              setSheet(() => driveEmail = null);
                            },
                      child: const Text('Google অ্যাকাউন্ট বদলান / সাইন আউট'),
                    ),
                  ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.backup_outlined),
                  title: const Text('ব্যাকআপ নিন'),
                  subtitle: const Text('প্রোফাইল ও আবেদনের ফাইল সেভ/শেয়ার'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _exportBackup();
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.restore_outlined),
                  title: const Text('ব্যাকআপ ফেরত আনুন'),
                  subtitle: const Text('আগের ব্যাকআপ ফাইল থেকে সব ফিরবে'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _importBackup();
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: const Text('গোপনীয়তা নীতি (Privacy Policy)'),
                  subtitle: const Text(
                      'jobhub.hsarder43.workers.dev/privacy-policy.html'),
                  trailing: const Icon(Icons.open_in_new),
                  onTap: () => openExternal(
                    context,
                    'https://jobhub.hsarder43.workers.dev/privacy-policy.html',
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.info_outline),
                  title: const Text('Job Hub'),
                  subtitle: Text('সংস্করণ ${bnNum(appRelease)}'),
                ),
              ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// ইন্টারনেটও নেই, cache করা সার্কুলারও নেই — নমুনা নয়,
  /// পরিষ্কার No internet পর্দা। Document/Profile/Tracker
  /// নিচের tab থেকে cache তথ্যে চলতেই থাকবে।
  Widget _noInternet() {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.wifi_off,
                size: 56, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 14),
            Text('No internet',
                style: theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text(
              'ইন্টারনেট সংযোগ নেই, আর আগের save করা সার্কুলারও নেই। '
              'নেট চালু করে আবার চেষ্টা করুন। প্রোফাইল, ডকুমেন্ট ও '
              'ট্র্যাকার ইন্টারনেট ছাড়াই চলবে।',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: widget.controller.refreshCirculars,
              icon: const Icon(Icons.refresh),
              label: const Text('আবার চেষ্টা করুন'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // সার্কুলার load/refresh শেষ হলে পর্দা নিজে হালনাগাদ হবে।
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => _buildHome(context),
    );
  }

  Widget _buildHome(BuildContext context) {
    final c = widget.controller;
    final profile = c.defaultProfile;
    final base = _base();
    final postMatches = _appliedPostsLast(_postMatches(base));
    final orgMatches = _appliedLast(_orgMatches(base));
    final visibleEmpty = postMatches.isEmpty && orgMatches.isEmpty;
    final personalizedCount =
        TeletalkService.personalized(c.circulars, c.defaultProfile).length;
    return Scaffold(
      body: SafeArea(
        child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InkWell(
                  onTap: widget.onOpenProfile,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      gradient: const LinearGradient(
                        colors: [Color(0xFF1565C0), Color(0xFF42A5F5)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x331565C0),
                          blurRadius: 10,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ListenableBuilder(
                          listenable: widget.controller,
                          builder: (context, _) {
                            final photo = _defaultPhotoPath();
                            return CircleAvatar(
                              radius: 30,
                              backgroundColor: Colors.white24,
                              backgroundImage: photo != null
                                  ? FileImage(File(photo))
                                  : null,
                              child: photo == null
                                  ? const Icon(Icons.person,
                                      color: Colors.white, size: 32)
                                  : null,
                            );
                          },
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                profile.get('nameEn').isNotEmpty
                                    ? profile.get('nameEn')
                                    : profile.profileName,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                              ),
                              if (profile.targets.isNotEmpty)
                                Text(
                                  'লক্ষ্য: ${profile.targets.join(' • ')}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(color: Colors.white70),
                                ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: Badge(
                            isLabelVisible: personalizedCount > 0,
                            label: Text(bnNum(personalizedCount)),
                            child: const Icon(Icons.notifications,
                                color: Colors.white),
                          ),
                          onPressed: _openNotifications,
                          tooltip: 'আপনার জন্য সার্কুলার',
                        ),
                        IconButton(
                          icon: const Icon(Icons.menu, color: Colors.white),
                          onPressed: _openSettings,
                          tooltip: 'মেনু ও সেটিংস',
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  decoration: const InputDecoration(
                    hintText: 'প্রতিষ্ঠান বা পদ খুঁজুন…',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) {
                    _searchDebounce?.cancel();
                    _searchDebounce =
                        Timer(const Duration(milliseconds: 300), () {
                      if (mounted) setState(() => _query = v);
                    });
                  },
                ),
                const SizedBox(height: 10),
                SegmentedButton<int>(
                  segments: [
                    ButtonSegment(value: 1, label: Text('সব সার্কুলার (${bnNum(c.circulars.fold<int>(0, (s, x) => s + x.designations.length))}টি পদ)')),
                    const ButtonSegment(value: 0, label: Text('আপনার জন্য')),
                    const ButtonSegment(value: 2, label: Text('সেভ করা')),
                  ],
                  selected: {_tab},
                  onSelectionChanged: (s) => setState(() => _tab = s.first),
                ),
                if (c.circularsNote != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    bnNum(c.circularsNote!),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: c.circularsLoading && c.circulars.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : visibleEmpty
                ? (c.circulars.isEmpty && !_searching)
                    ? _noInternet()
                    : Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _tab == 0 && profile.targets.isEmpty
                                ? 'প্রোফাইলে আপনার লক্ষ্য পদ set করুন — তাহলে মিলে যাওয়া সার্কুলার এখানে আসবে।'
                                : 'কোনো সার্কুলার পাওয়া যায়নি।',
                            textAlign: TextAlign.center,
                          ),
                          if (_tab == 0 && profile.targets.isEmpty) ...[
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: widget.onOpenProfile,
                              child: const Text('প্রোফাইলে যাই'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: c.refreshCirculars,
                    // ListView.builder: শুধু পর্দায় দেখা card তৈরি হয়,
                    // তালিকার সব card প্রতি build-এ নয় (typing lag fix)।
                    // পদে মিললে পদ-কার্ড আগে, প্রতিষ্ঠানে মিললে
                    // প্রতিষ্ঠান-কার্ড; দুটোতেই মিললে দুটোই।
                    child: Builder(
                      builder: (context) {
                        final postHeader =
                            (_searching && postMatches.isNotEmpty) ? 1 : 0;
                        final orgHeader = (_searching &&
                                postMatches.isNotEmpty &&
                                orgMatches.isNotEmpty)
                            ? 1
                            : 0;
                        final itemCount = postHeader +
                            postMatches.length +
                            orgHeader +
                            orgMatches.length;
                        Widget sectionHeader(String text) => Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 10, 16, 2),
                              child: Text(
                                text,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                            );
                        return ListView.builder(
                          itemCount: itemCount,
                          itemBuilder: (context, index) {
                            var i = index;
                            if (postHeader == 1) {
                              if (i == 0) {
                                return sectionHeader(
                                    'পদ অনুযায়ী ফল (${bnNum(postMatches.length)}টি)');
                              }
                              i -= 1;
                            }
                            if (i < postMatches.length) {
                              final (circular, d) = postMatches[i];
                              return _postCard(circular, d);
                            }
                            i -= postMatches.length;
                            if (orgHeader == 1) {
                              if (i == 0) {
                                return sectionHeader(
                                    'প্রতিষ্ঠান অনুযায়ী ফল (${bnNum(orgMatches.length)}টি)');
                              }
                              i -= 1;
                            }
                            return _circularCard(orgMatches[i]);
                          },
                        );
                      },
                    ),
                  ),
          ),
          // Hanif Sarder-এর প্রোফাইল থাকলে বিজ্ঞাপনের জায়গাটাই
          // থাকবে না — banner তৈরি/লোডই হবে না। প্রোফাইল লোড
          // শেষ হলেই ListenableBuilder আবার যাচাই করে।
          ListenableBuilder(
            listenable: widget.controller,
            // খালি/loading পর্দায় banner নয়; মালিকের প্রোফাইল
            // থাকলেও নয় (adsEnabled)।
            builder: (context, _) => widget.controller.adsEnabled &&
                    !visibleEmpty &&
                    !(c.circularsLoading && c.circulars.isEmpty)
                ? const Padding(
                    padding: EdgeInsets.fromLTRB(12, 6, 12, 10),
                    child: AdBanner(),
                  )
                : const SizedBox.shrink(),
          ),
        ],
        ),
      ),
    );
  }
}
