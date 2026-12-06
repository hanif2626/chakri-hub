import 'package:flutter/services.dart';

/// Android-এর বর্তমান ডিফল্ট অটোফিল সার্ভিসের অবস্থা।
class AutofillStatus {
  final bool isJobHub;
  final bool hasCurrent;
  final String? currentLabel;

  const AutofillStatus({
    required this.isJobHub,
    required this.hasCurrent,
    this.currentLabel,
  });

  static Future<AutofillStatus> load() => AutofillStatusService.load();

  static Future<void> openSettings() => AutofillStatusService.openSettings();
}

/// ডিফল্ট অটোফিল বদলাতে বাধ্য না করে শুধু বর্তমান অবস্থা জানা ও
/// ব্যবহারকারী চাইলে সেটিংস খোলার জন্য।
class AutofillStatusService {
  static const _channel = MethodChannel('jobhub/settings');

  static Future<AutofillStatus> load() async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'getAutofillStatus',
      );
      final label = result?['currentLabel'];
      return AutofillStatus(
        isJobHub: result?['isJobHub'] == true,
        hasCurrent: result?['hasCurrent'] == true,
        currentLabel: label is String && label.trim().isNotEmpty
            ? label.trim()
            : null,
      );
    } catch (_) {
      return const AutofillStatus(
        isJobHub: false,
        hasCurrent: false,
        currentLabel: null,
      );
    }
  }

  static Future<void> openSettings() async {
    try {
      await _channel.invokeMethod('openAutofillSettings');
    } catch (_) {}
  }
}
