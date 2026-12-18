import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

/// প্রথমবার অ্যাপ খুললে দরকারি সব permission একবারেই নেওয়া হয় —
/// এরপর আর কখনো বারবার চাওয়া হবে না (মালিকের নির্দেশ)।
class OnboardingScreen extends StatefulWidget {
  final VoidCallback onDone;
  const OnboardingScreen({super.key, required this.onDone});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  bool _asking = false;

  Future<void> _askAllOnce() async {
    if (_asking) return;
    setState(() => _asking = true);
    try {
      // একবারেই সব: নোটিফিকেশন + ছবি/ডকুমেন্ট।
      await [Permission.notification, Permission.photos].request();
    } catch (_) {}
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Icon(Icons.work, size: 72, color: theme.colorScheme.primary),
              const SizedBox(height: 20),
              Text(
                'Job Hub-এ স্বাগতম',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Text(
                'নতুন সার্কুলারের খবর পেতে নোটিফিকেশন আর ছবি/স্বাক্ষর '
                'রাখতে গ্যালারির অনুমতি লাগবে। অনুমতি শুধু এই একবারই '
                'চাওয়া হবে।',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: 28),
              FilledButton(
                onPressed: _asking ? null : _askAllOnce,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: Text(_asking ? 'অপেক্ষা করুন…' : 'অনুমতি দিয়ে শুরু করুন'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _asking ? null : widget.onDone,
                child: const Text('এড়িয়ে যাই'),
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }
}
