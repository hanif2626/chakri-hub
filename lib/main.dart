import 'package:flutter/material.dart';
import 'screens/screens.dart';

void main() => runApp(const ChakriHubApp());

class ChakriHubApp extends StatelessWidget {
  const ChakriHubApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'চাকুরি Hub',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0EA5A5)),
        scaffoldBackgroundColor: const Color(0xFFFFF7ED),
        useMaterial3: true,
      ),
      home: const RootScreen(),
    );
  }
}

class RootScreen extends StatefulWidget {
  const RootScreen({super.key});
  @override
  State<RootScreen> createState() => _RootScreenState();
}

class _RootScreenState extends State<RootScreen> {
  int _index = 0;
  static const _pages = [
    HomeScreen(),
    ProfileListScreen(),
    TrackerScreen(),
    DocumentsScreen(),
    AutofillOnboardingScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _pages[_index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home), label: 'হোম'),
          NavigationDestination(icon: Icon(Icons.person), label: 'প্রোফাইল'),
          NavigationDestination(icon: Icon(Icons.track_changes), label: 'ট্র্যাকার'),
          NavigationDestination(icon: Icon(Icons.folder), label: 'ডকুমেন্ট'),
          NavigationDestination(icon: Icon(Icons.auto_fix_high), label: 'অটোফিল'),
        ],
      ),
    );
  }
}
