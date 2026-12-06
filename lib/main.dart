import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_controller.dart';
import 'screens/documents_screen.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/profile_screens.dart';
import 'screens/tracker_screen.dart';
import 'screens/update_screen.dart';
import 'services/update_service.dart';

void main() => runApp(const ChakriHubApp());

class ChakriHubApp extends StatelessWidget {
  const ChakriHubApp({super.key});

  @override
  Widget build(BuildContext context) {
    final base = ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF009444)),
      scaffoldBackgroundColor: const Color(0xFFF6FBF7),
      useMaterial3: true,
    );
    return MaterialApp(
      title: 'চাকুরি Hub',
      debugShowCheckedModeBanner: false,
      theme: base.copyWith(
        textTheme: GoogleFonts.notoSerifBengaliTextTheme(base.textTheme),
      ),
      home: const RootScreen(),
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
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final updateFuture = UpdateService().checkForUpdate();
    await _controller.load();
    _setupDone = await _controller.store.isSetupDone();
    _update = await updateFuture;
    if (mounted) setState(() => _updateChecked = true);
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
              Text('চাকুরি Hub',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
              SizedBox(height: 16),
              CircularProgressIndicator(),
            ],
          ),
        ),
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

    return Scaffold(
      body: pages[_index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home), label: 'হোম'),
          NavigationDestination(icon: Icon(Icons.person), label: 'প্রোফাইল'),
          NavigationDestination(icon: Icon(Icons.folder), label: 'ডকুমেন্ট'),
          NavigationDestination(
              icon: Icon(Icons.track_changes), label: 'ট্র্যাকার'),
        ],
      ),
    );
  }
}
