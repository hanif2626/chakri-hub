import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';
import 'admit_check_service.dart';
import 'circular_check_service.dart';
import 'notice_service.dart';
import 'notification_service.dart';

/// WorkManager-এর background এন্ট্রি পয়েন্ট — অ্যাপ বন্ধ থাকলেও
/// নির্দিষ্ট সময় পরপর নতুন সার্কুলার চেক করে।
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    if (task != CircularCheckService.taskName) return true;
    try {
      WidgetsFlutterBinding.ensureInitialized();
      await NotificationService.initialize();
      await CircularCheckService().checkNow(notify: true);
      await AdmitCheckService().checkNow();
      await NoticeService().checkNewResults();
      return true;
    } catch (_) {
      // ব্যর্থ হলে WorkManager পরে আবার চেষ্টা করবে।
      return false;
    }
  });
}

/// প্রতি ঘণ্টায় (ইন্টারনেট থাকলে) নতুন সার্কুলার চেকের কাজ নিবন্ধন করে।
/// অ্যাপ চালু হলেই ডাকা হয়; আগের নিবন্ধন থাকলে হালনাগাদ হয়।
Future<void> registerCircularCheckTask() async {
  await Workmanager().initialize(callbackDispatcher);
  await Workmanager().registerPeriodicTask(
    CircularCheckService.uniqueName,
    CircularCheckService.taskName,
    frequency: const Duration(hours: 1),
    constraints: Constraints(networkType: NetworkType.connected),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
  );
}
