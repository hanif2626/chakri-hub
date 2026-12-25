import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';
import 'admit_check_service.dart';
import 'backup_service.dart';
import 'profile_store.dart';
import 'circular_check_service.dart';
import 'notice_service.dart';
import 'notification_service.dart';

/// WorkManager-এর background এন্ট্রি পয়েন্ট — অ্যাপ বন্ধ থাকলেও
/// নির্দিষ্ট সময় পরপর নতুন সার্কুলার চেক করে।
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    if (task == autoBackupTaskName) {
      try {
        await BackupService(ProfileStore()).runAutoBackupIfDue();
        return true;
      } catch (_) {
        return false; // backoff দিয়ে আবার চেষ্টা হবে
      }
    }
    if (task != CircularCheckService.taskName) return true;
    var ok = false;
    try {
      await NotificationService.initialize();
    } catch (_) {
      // initialize ব্যর্থ হলেও চেক চলবে; notification দেখানোর
      // সময় আবার চেষ্টা হবে, ব্যর্থ হলে seen save হবে না।
    }
    try {
      // হালকা probe-ভিত্তিক চেক; নেটওয়ার্ক ব্যর্থ হলে false আসে,
      // তখন WorkManager backoff দিয়ে আবার চেষ্টা করে।
      ok = await CircularCheckService().checkBackground();
    } catch (_) {
      ok = false;
    }
    // অ্যাডমিট/রেজাল্ট চেক আলাদা — একটা ব্যর্থ হলেও অন্যটা চলবে,
    // আর সার্কুলার চেকের retry সিদ্ধান্ত এগুলোর উপর নির্ভর করে না।
    try {
      await AdmitCheckService().checkNow();
    } catch (_) {}
    try {
      await NoticeService().checkNewResults();
    } catch (_) {}
    return ok;
  });
}

/// প্রতি ঘণ্টায় (ইন্টারনেট থাকলে) নতুন সার্কুলার চেকের কাজ নিবন্ধন করে।
/// অ্যাপ চালু হলেই ডাকা হয়; আগের নিবন্ধন থাকলে হালনাগাদ হয়।
/// ব্যর্থ হলে পরের ঘণ্টা পর্যন্ত অপেক্ষা নয় — exponential backoff-এ
/// (১০ মিনিট থেকে শুরু) আবার চেষ্টা হয়।
Future<void> registerCircularCheckTask() async {
  await Workmanager().initialize(callbackDispatcher);
  await Workmanager().registerPeriodicTask(
    CircularCheckService.uniqueName,
    CircularCheckService.taskName,
    frequency: const Duration(hours: 1),
    constraints: Constraints(networkType: NetworkType.connected),
    // keep: প্রতি app খোলায় ঘণ্টার হিসাব reset হবে না।
    existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    backoffPolicy: BackoffPolicy.exponential,
    backoffPolicyDelay: const Duration(minutes: 10),
  );
}

const autoBackupUniqueName = 'jobhub-auto-backup';
const autoBackupTaskName = 'auto-backup';

/// বাছা ব্যবধান অনুযায়ী অটো ব্যাকআপের background কাজ নিবন্ধন করে।
/// বন্ধ থাকলে আগের নিবন্ধন বাতিল হয়। ইন্টারনেট লাগে না — ফাইল
/// ফোনের ভেতরেই তৈরি হয়, তাই network শর্ত দেওয়া হয়নি।
/// WorkManager-এর সময় হুবহু নয় (Android নিজে ঠিক করে কখন
/// চালাবে), তাই অ্যাপ খোলার সময়ও due কিনা যাচাই হয়।
Future<void> registerAutoBackupTask() async {
  final freq = AutoBackupFrequency.fromStorage(
      await ProfileStore().autoBackupFrequency());
  await Workmanager().initialize(callbackDispatcher);
  if (freq.interval == null) {
    await Workmanager().cancelByUniqueName(autoBackupUniqueName);
    return;
  }
  await Workmanager().registerPeriodicTask(
    autoBackupUniqueName,
    autoBackupTaskName,
    frequency: freq.interval!,
    existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
    backoffPolicy: BackoffPolicy.exponential,
    backoffPolicyDelay: const Duration(minutes: 30),
  );
  // background কাজ কোনো ফোনে দেরি করলে অ্যাপ খোলার সময়ই
  // ব্যবধান পেরোনো ব্যাকআপটা হয়ে যাবে।
  try {
    await BackupService(ProfileStore()).runAutoBackupIfDue();
  } catch (_) {}
}
