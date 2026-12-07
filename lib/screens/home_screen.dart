import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_controller.dart';
import '../models/models.dart';
import '../services/autofill_status_service.dart';
import '../services/teletalk_service.dart';
import '../services/theme_settings.dart';
import 'designation_screen.dart';
import 'pdf_screen.dart';

/// AdMob banner (এখন Google-এর টেস্ট বিজ্ঞাপন; আসল ID পরে বসবে)।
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
    _ad = BannerAd(
      adUnitId: 'ca-app-pub-3940256099942544/6300978111',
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
    final theme = Theme.of(context);
    if (_loaded && _ad != null) {
      return SizedBox(
        width: _ad!.size.width.toDouble(),
        height: _ad!.size.height.toDouble(),
        child: AdWidget(ad: _ad!),
      );
    }
    return Container(
      height: 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        'বিজ্ঞাপনের জায়গা',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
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

  List<Circular> _visible() {
    final c = widget.controller;
    final base = _tab == 0
        ? TeletalkService.personalized(c.circulars, c.defaultProfile)
        : _tab == 2
            ? c.circulars.where((x) => c.isSavedCircular(x.id)).toList()
            : c.circulars;
    if (_query.trim().isEmpty) return base;
    final q = _query.trim().toLowerCase();
    return base.where((circular) {
      final hay = [
        circular.orgName,
        circular.orgNameBn,
        ...circular.designations.map((d) => '${d.titleBn} ${d.titleEn}'),
      ].join(' ').toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  DocumentEntry? _docOf(String typePart) {
    for (final d in widget.controller.documents) {
      if (d.type.contains(typePart) && d.path.isNotEmpty) return d;
    }
    return null;
  }

  Future<void> _openPdf(Circular circular) async {
    final c = widget.controller;
    String? url;
    for (final d in circular.designations) {
      url = await c.teletalk.fetchAdvertisementUrl(d.primaryId);
      if (url != null) break;
    }
    url ??= circular.designations.isNotEmpty
        ? circular.designations.first.detailsUrl
        : null;
    if (!mounted || url == null) return;
    if (url.toLowerCase().contains('.pdf')) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PdfScreen(title: circular.org, url: url!),
        ),
      );
      return;
    }
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Widget _circularCard(Circular circular) {
    final theme = Theme.of(context);
    final days = circular.daysLeft;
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
                if (days != null)
                  Chip(
                    label: Text(
                      days < 0 ? 'সময় শেষ' : 'আর ${bnNum(days)} দিন',
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 6),
            for (final d in circular.designations.take(3))
              Text(
                '• ${d.title}${d.vacancy == null ? '' : ' — ${bnNum(d.vacancy)}টি'}',
                style: theme.textTheme.bodyMedium,
              ),
            if (circular.designations.length > 3)
              Text(
                'আরো ${bnNum(circular.designations.length - 3)}টি পদ…',
                style: theme.textTheme.bodySmall,
              ),
            const SizedBox(height: 6),
            if (circular.deadline != null)
              Text(
                'শেষ তারিখ: ${bnDate(circular.deadline)}',
                style: theme.textTheme.bodySmall,
              ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => DesignationScreen(
                          controller: widget.controller,
                          circular: circular,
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
                    onPressed: () => _openPdf(circular),
                    icon: const Icon(Icons.picture_as_pdf),
                    label: const Text('Circular PDF'),
                  ),
                ),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: widget.controller.isSavedCircular(circular.id)
                      ? 'সেভ করা আছে'
                      : 'সেভ করুন',
                  icon: Icon(widget.controller.isSavedCircular(circular.id)
                      ? Icons.bookmark
                      : Icons.bookmark_border),
                  onPressed: () => widget.controller.setSavedCircular(
                      circular.id,
                      !widget.controller.isSavedCircular(circular.id)),
                ),
                IconButton(
                  tooltip: 'শেয়ার করুন',
                  icon: const Icon(Icons.share),
                  onPressed: () => _shareCircular(circular),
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
        .map((d) => '• ${d.title}${d.vacancy == null ? '' : ' — ${bnNum(d.vacancy)}টি'}')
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
                            builder: (_) => DesignationScreen(
                              controller: c,
                              circular: circular,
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

  Future<void> _openSettings() async {
    final store = widget.controller.store;
    var notif = await store.circularNotificationsEnabled();
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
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
                  subtitle: const Text('আপনার লক্ষ্যের নতুন সার্কুলার এলে জানাবে'),
                  value: notif,
                  onChanged: (v) async {
                    setSheet(() => notif = v);
                    await store.setCircularNotificationsEnabled(v);
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.auto_fix_high),
                  title: const Text('অটোফিল সেটিংস'),
                  subtitle: const Text(
                      'Chrome-এর জন্য ঐচ্ছিক; অ্যাপের ভেতরের পূরণই মূল পথ'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => AutofillStatusService.openSettings(),
                ),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.info_outline),
                  title: Text('Job Hub'),
                  subtitle: Text('সংস্করণ ৪৯'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final profile = c.defaultProfile;
    final visible = _visible();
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
                        CircleAvatar(
                          radius: 30,
                          backgroundColor: Colors.white24,
                          backgroundImage: _docOf('ছবি') != null
                              ? FileImage(File(_docOf('ছবি')!.path))
                              : null,
                          child: _docOf('ছবি') == null
                              ? const Icon(Icons.person,
                                  color: Colors.white, size: 32)
                              : null,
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
                  onChanged: (v) => setState(() => _query = v),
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
                    c.circularsNote!,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: c.circularsLoading && c.circulars.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : visible.isEmpty
                ? Center(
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
                    child: ListView.builder(
                      itemCount: visible.length,
                      itemBuilder: (_, i) => _circularCard(visible[i]),
                    ),
                  ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: AdBanner(),
          ),
        ],
        ),
      ),
    );
  }
}
