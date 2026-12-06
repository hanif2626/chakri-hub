import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../services/autofill_status_service.dart';

/// প্রথমবার অ্যাপ খুললে সহজ ধাপে দরকারি permission নেওয়া হয়।
/// প্রতিটি ধাপ এড়িয়ে যাওয়া যায়, তবে চালু করলে সুবিধা বেশি।
class OnboardingScreen extends StatefulWidget {
  final VoidCallback onDone;
  const OnboardingScreen({super.key, required this.onDone});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _step = 0;

  Future<void> _requestNotifications() async {
    try {
      await Permission.notification.request();
    } catch (_) {}
  }

  Future<void> _requestPhotos() async {
    try {
      await Permission.photos.request();
    } catch (_) {}
  }

  Widget _stepCard({
    required IconData icon,
    required String title,
    required String body,
    required String buttonLabel,
    required VoidCallback onButton,
    String? secondaryButtonLabel,
    VoidCallback? onSecondaryButton,
  }) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Icon(icon, size: 72, color: theme.colorScheme.primary),
        const SizedBox(height: 20),
        Text(
          title,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          body,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: 28),
        FilledButton(
          onPressed: onButton,
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16),
          ),
          child: Text(buttonLabel),
        ),
        if (secondaryButtonLabel != null && onSecondaryButton != null) ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed: onSecondaryButton,
            child: Text(secondaryButtonLabel),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final steps = <Widget>[
      _stepCard(
        icon: Icons.auto_fix_high,
        title: 'অটোফিল সার্ভিস বদলাতে হবে না',
        body: 'Google, My Manager বা অন্য পাসওয়ার্ড ম্যানেজার যেটা আছে সেটাই থাকবে। Job Hub আবেদনের ফর্ম অ্যাপের ভেতরেই পূরণ করবে, তাই ডিফল্ট অটোফিল বদলানোর দরকার নেই।',
        buttonLabel: 'বুঝেছি',
        onButton: () => setState(() => _step++),
        secondaryButtonLabel: 'Chrome-এর জন্য ঐচ্ছিক অটোফিল',
        onSecondaryButton: AutofillStatusService.openSettings,
      ),
      _stepCard(
        icon: Icons.notifications_active,
        title: 'নোটিফিকেশন চালু করুন',
        body: 'নতুন সার্কুলার এলে আর আবেদনের শেষ তারিখ কাছে এলে আমরা জানিয়ে দেব।',
        buttonLabel: 'নোটিফিকেশন চালু করুন',
        onButton: _requestNotifications,
      ),
      _stepCard(
        icon: Icons.folder_open,
        title: 'ডকুমেন্ট রাখার অনুমতি',
        body: 'ছবি, স্বাক্ষর আর সার্টিফিকেট অ্যাপে রাখতে গ্যালারি/ফাইলের অনুমতি লাগবে।',
        buttonLabel: 'অনুমতি দিন',
        onButton: _requestPhotos,
      ),
    ];

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < steps.length; i++)
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: i == _step ? 28 : 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: i == _step
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                ],
              ),
              const Spacer(),
              steps[_step],
              const Spacer(),
              Row(
                children: [
                  TextButton(
                    onPressed: widget.onDone,
                    child: const Text('এড়িয়ে যাই'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () {
                      if (_step < steps.length - 1) {
                        setState(() => _step++);
                      } else {
                        widget.onDone();
                      }
                    },
                    child: Text(
                      _step < steps.length - 1 ? 'পরের ধাপ' : 'শুরু করুন',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
