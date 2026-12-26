import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:permission_handler/permission_handler.dart';

import 'app_controller.dart';
import 'screens/apply_filler_screen.dart';
import 'screens/auto_backup_screen.dart';
import 'screens/documents_screen.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/policy_screen.dart';
import 'screens/pdf_screen.dart';
import 'screens/profile_screens.dart';
import 'screens/tracker_screen.dart';
import 'screens/update_screen.dart';
import 'services/background_tasks.dart';
import 'services/drive_backup_service.dart';
import 'services/profile_store.dart';
import 'services/notification_service.dart';
import 'services/theme_settings.dart';
import 'services/update_service.dart';

final navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // থিমের সেটিংস স্থানীয় ও দ্রুত; তবু আটকে গেলে পর্দা আটকাবে না।
  try {
    await ThemeSettings.load().timeout(const Duration(seconds: 3));
  } catch (_) {}
  // পর্দা আগে: ads/PDF/notification তৈরি শেষ হওয়ার অপেক্ষায়
  // প্রথম পর্দা আটকে থাকবে না, এগুলো পেছনে তৈরি হবে।
  runApp(const JobHubApp());
  unawaited(_initServices());
}

Future<void> _initServices() async {
  // নোটিফিকেশন সবার আগে: অ্যাপ বন্ধ থাকা অবস্থায় নোটিফিকেশন
  // চেপে খুললে launch payload যাতে তাড়াতাড়ি হাতে আসে।
  // প্রতিটা কাজ আলাদা try-তে: একটা ব্যর্থ হলে বাকিগুলো আটকাবে না।
  try {
    await NotificationService.initialize()
        .timeout(const Duration(seconds: 5), onTimeout: () {});
  } catch (_) {
    // নোটিফিকেশন সেটআপ ব্যর্থ হলেও অ্যাপ চলবে।
  }
  // Drive অটো ব্যাকআপ due থাকলে সবার আগে শুরু: আগে এটা PDF/ads
  // তৈরি শেষ হওয়ার পরে ছিল, তাই অল্প সময়ের জন্য অ্যাপ খুলে
  // বন্ধ করে দিলে ব্যাকআপ শুরুই হতো না। ব্যর্থ হলে কারণ শেষ
  // চেষ্টায় সেভ থাকে (Settings-এ দেখা যাবে)।
  unawaited(DriveBackupService(ProfileStore()).autoBackupIfDue());
  try {
    await registerCircularCheckTask()
        .timeout(const Duration(seconds: 5), onTimeout: () {});
  } catch (_) {}
  try {
    // ভেতরে due লোকাল ব্যাকআপও হয়, তাই সময় একটু বেশি।
    await registerAutoBackupTask()
        .timeout(const Duration(seconds: 15), onTimeout: () {});
  } catch (_) {}
  try {
    await registerDriveAutoBackupTask()
        .timeout(const Duration(seconds: 5), onTimeout: () {});
  } catch (_) {}
  try {
    await pdfrxFlutterInitialize().timeout(const Duration(seconds: 10));
  } catch (_) {}
  try {
    await MobileAds.instance
        .initialize()
        .timeout(const Duration(seconds: 10));
  } catch (_) {}
}

class JobHubApp extends StatelessWidget {
  const JobHubApp({super.key});

  @override
  Widget build(BuildContext context) {
    final base = ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1565C0)),
      scaffoldBackgroundColor: const Color(0xFFF5F8FF),
      useMaterial3: true,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFF3949AB),
          foregroundColor: Colors.white,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
      ),
    );
    final darkScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF1565C0),
      brightness: Brightness.dark,
    );
    final darkBase = ThemeData(
      colorScheme: darkScheme,
      scaffoldBackgroundColor: darkScheme.surface,
      useMaterial3: true,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFF283593),
          foregroundColor: Colors.white,
        ),
      ),
    );
    return ValueListenableBuilder<bool>(
      valueListenable: ThemeSettings.dark,
      builder: (context, dark, _) => MaterialApp(
        title: 'Job Hub',
        navigatorKey: navigatorKey,
        debugShowCheckedModeBanner: false,
        theme: base.copyWith(
          textTheme: GoogleFonts.notoSerifBengaliTextTheme(base.textTheme),
        ),
        darkTheme: darkBase.copyWith(
          textTheme: GoogleFonts.notoSerifBengaliTextTheme(darkBase.textTheme),
        ),
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        home: const RootScreen(),
      ),
    );
  }
}

/// অ্যাপ খুললেই প্রথমে আপডেট যাচাই; আপডেট থাকলে আপডেট পেজ,
/// তারপর প্রথমবারের সেটআপ, তারপর হোম। ব্যর্থতায় অ্যাপ আটকায় না।
class RootScreen extends StatefulWidget {
  const RootScreen({super.key});
  @override
  State<RootScreen> createState() => _RootScreenState();
}

class _RootScreenState extends State<RootScreen> {
  final AppController _controller = AppController();
  UpdateInfo? _update;
  bool _updateChecked = false;
  bool _setupDone = true;
  bool _policyAccepted = true;
  bool _autoBackupPromptShown = true;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    NotificationService.tappedSeq.addListener(_onNotificationTap);
    _initDeepLinks();
    _init();
  }

  @override
  void dispose() {
    NotificationService.tappedSeq.removeListener(_onNotificationTap);
    _linkSub?.cancel();
    super.dispose();
  }

  StreamSubscription<Uri>? _linkSub;

  void _initDeepLinks() {
    final appLinks = AppLinks();
    appLinks.getInitialLink().then((uri) {
      if (uri != null) _handleDeepLink(uri);
    }).catchError((_) {});
    _linkSub = appLinks.uriLinkStream.listen(_handleDeepLink,
        onError: (_) {});
  }

  void _handleDeepLink(Uri uri) {
    if (uri.scheme != 'jobhub' || uri.host != 'circular') return;
    final id = uri.pathSegments.isNotEmpty ? uri.pathSegments.first : '';
    if (id.isEmpty) return;
    // সার্কুলার লোড না হলে একটু পরে আবার চেষ্টা।
    void open() {
      for (final circular in _controller.circulars) {
        if (circular.id == id) {
          navigatorKey.currentState?.push(
            MaterialPageRoute(
              builder: (_) => ApplyFillerScreen(
                  controller: _controller,
                  circular: circular,
                  designation: circular.designations.first,
                  url: ApplyFillerScreen.postsUrl(circular),
                  autoSelectPost: false,
                ),
            ),
          );
          return;
        }
      }
    }

    if (_controller.circulars.isEmpty) {
      Future.delayed(const Duration(seconds: 3), open);
    } else {
      open();
    }
  }

  void _onNotificationTap() =>
      _handleNotificationPayload(NotificationService.tappedPayload.value);

  /// নোটিফিকেশনে চাপ দিলে সরাসরি সেই সার্কুলারের PDF খোলে
  /// (অ্যাপের ভেতরের viewer-এ, সংখ্যাগরিষ্ঠ file বেছে)।
  /// payload-এ পদগুলোর primaryId থাকে বলে তালিকায় সার্কুলার
  /// না থাকলেও PDF খোলে; পুরনো payload হলে তালিকা থেকে খোঁজে।
  /// অ্যাডমিট/রেজাল্ট নোটিশে ট্র্যাকার, সারাংশ/পরীক্ষামূলকে হোম।
  void _handleNotificationPayload(String? payload) {
    if (payload == null || !mounted) return;
    if (payload.startsWith('tracker:')) {
      setState(() => _index = 3);
      return;
    }
    final target = NotificationService.parseCircularPayload(payload);
    if (target == null) {
      setState(() => _index = 0);
      return;
    }
    Future<void> open() async {
      var title = target.org;
      var primaryIds = target.primaryIds;
      if (primaryIds.isEmpty) {
        // পুরনো payload: তালিকা লোড হওয়া পর্যন্ত অল্প অপেক্ষা।
        for (var attempt = 0; attempt < 4 && primaryIds.isEmpty; attempt++) {
          for (final circular in _controller.circulars) {
            if (circular.id != target.id) continue;
            title = circular.org;
            primaryIds = [
              for (final d in circular.designations) d.primaryId
            ];
            break;
          }
          if (primaryIds.isEmpty) {
            await Future.delayed(const Duration(seconds: 2));
          }
        }
      }
      if (!mounted) return;
      if (primaryIds.isEmpty) {
        setState(() => _index = 0);
        return;
      }
      final context = navigatorKey.currentContext ?? this.context;
      await openCircularPdf(
        context,
        title: title.isEmpty ? 'সার্কুলার' : title,
        primaryIds: primaryIds,
        fetchAdvertisementUrl: _controller.teletalk.fetchAdvertisementUrl,
        fetchMajorityAdvertisementUrl:
            _controller.teletalk.fetchMajorityAdvertisementUrl,
      );
    }

    open();
  }

  Future<void> _init() async {
    // কোনো ধাপ ব্যর্থ/ধীর হলেও splash spinner-এ আটকে থাকা যাবে না —
    // শেষ পর্যন্ত হোম খুলবেই।
    try {
      final updateFuture = UpdateService()
          .checkForUpdate()
          .timeout(const Duration(seconds: 6), onTimeout: () => null);
      await _controller.load();
      _setupDone = await _controller.store.isSetupDone();
      _policyAccepted =
          await _controller.store.acceptedPolicyVersion() >= policyVersion;
      _autoBackupPromptShown =
          await _controller.store.autoBackupPromptShown();
      _update = await updateFuture;
    } catch (_) {
      _update = null;
    } finally {
      if (mounted) setState(() => _updateChecked = true);
    }
    // নোটিফিকেশন থেকে অ্যাপ খুললে সেই সার্কুলারের PDF-এ যাই।
    // initialize শেষ না হলে launch payload হাতে আসে না, তাই
    // আগে অপেক্ষা (আগে এই দৌড়ে payload হারিয়ে যেত)।
    try {
      await NotificationService.initialize()
          .timeout(const Duration(seconds: 5), onTimeout: () {});
    } catch (_) {}
    final launchPayload = NotificationService.launchPayload;
    NotificationService.launchPayload = null;
    _handleNotificationPayload(launchPayload);
    _maybePromptBattery();
  }

  /// Battery "No restrictions" চালু না থাকলে একবারই মনে করিয়ে
  /// দিই — নইলে Vivo-র battery সাশ্রয় background চেক আটকে দেয় আর
  /// অ্যাপ বন্ধ থাকলে নোটিফিকেশন আসে না। চালু হয়ে গেলে আর নয়।
  Future<void> _maybePromptBattery() async {
    try {
      if (!mounted || _update != null || !_setupDone) return;
      if (!await _controller.store.circularNotificationsEnabled()) return;
      final status = await Permission.ignoreBatteryOptimizations.status;
      if (status.isGranted) return;
      final last = await _controller.store.loadBatteryPromptAt();
      if (last != null) return; // একবারই মনে করানো হবে, বারবার নয়
      await _controller.store.saveBatteryPromptAt(DateTime.now());
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('অ্যাপ বন্ধ থাকলেও নোটিফিকেশন পেতে'),
          content: const Text(
            'ফোনের battery সাশ্রয় background চেক আটকে দিলে অ্যাপ বন্ধ '
            'থাকা অবস্থায় নতুন সার্কুলারের নোটিফিকেশন আসবে না।\n\n'
            'অ্যাপ সেটিংসে Battery অংশে "No restrictions" বেছে নিন। '
            'সাথে autostart-ও চালু রাখুন: Settings → Apps → Job Hub '
            'থেকে (Vivo-তে iManager → Autostart manager)।',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('পরে'),
            ),
            FilledButton(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                try {
                  await openAppSettings();
                } catch (_) {}
              },
              child: const Text('অ্যাপ সেটিংস খুলুন'),
            ),
          ],
        ),
      );
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (!_updateChecked) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.work, size: 64, color: Color(0xFF009444)),
              SizedBox(height: 16),
              Text(
                'Job Hub',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 16),
              CircularProgressIndicator(),
            ],
          ),
        ),
      );
    }

    // প্রথমবার: নীতি পড়ে সম্মতি না দিলে অ্যাপের ভেতরে ঢোকা যাবে না।
    if (!_policyAccepted) {
      return PolicyScreen(
        onAccept: () async {
          await _controller.store.acceptPolicy(policyVersion);
          if (mounted) setState(() => _policyAccepted = true);
        },
      );
    }

    // নীতিতে সম্মতির পর একবারই: অটো ব্যাকাপ চালু করার পর্দা।
    if (!_autoBackupPromptShown) {
      return AutoBackupScreen(
        controller: _controller,
        onDone: () async {
          await _controller.store.setAutoBackupPromptShown();
          if (mounted) setState(() => _autoBackupPromptShown = true);
        },
      );
    }

    if (_update != null) {
      return UpdateScreen(
        info: _update!,
        onSkip: () => setState(() => _update = null),
      );
    }

    if (!_setupDone) {
      return OnboardingScreen(
        onDone: () async {
          await _controller.store.setSetupDone();
          if (mounted) setState(() => _setupDone = true);
        },
      );
    }

    final pages = [
      HomeScreen(
        controller: _controller,
        onOpenProfile: () => setState(() => _index = 1),
      ),
      ProfileListScreen(controller: _controller),
      DocumentsScreen(controller: _controller),
      TrackerScreen(controller: _controller),
    ];

    final dark = Theme.of(context).brightness == Brightness.dark;
    final navColors = dark
        ? const [
            Color(0xFF81C784),
            Color(0xFF64B5F6),
            Color(0xFFFFB74D),
            Color(0xFFCE93D8),
          ]
        : const [
            Color(0xFF2E7D32),
            Color(0xFF1565C0),
            Color(0xFFEF6C00),
            Color(0xFF6A1B9A),
          ];
    return Scaffold(
      body: pages[_index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.home_outlined, color: navColors[0]),
            selectedIcon: Icon(Icons.home, color: navColors[0]),
            label: 'হোম',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline, color: navColors[1]),
            selectedIcon: Icon(Icons.person, color: navColors[1]),
            label: 'প্রোফাইল',
          ),
          NavigationDestination(
            icon: Icon(Icons.folder_outlined, color: navColors[2]),
            selectedIcon: Icon(Icons.folder, color: navColors[2]),
            label: 'ডকুমেন্ট',
          ),
          NavigationDestination(
            icon: Icon(Icons.track_changes_outlined, color: navColors[3]),
            selectedIcon: Icon(Icons.track_changes, color: navColors[3]),
            label: 'ট্র্যাকার',
          ),
        ],
      ),
    );
  }
}
