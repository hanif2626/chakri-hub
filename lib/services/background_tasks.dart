import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';
import 'admit_check_service.dart';
import 'backup_service.dart';
import 'drive_backup_service.dart';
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
        // কারণ শেষ চেষ্টায় সেভ হয়েছে (Settings-এ দেখা যাবে);
        // false দিলে backoff দিয়ে আবার চেষ্টা হবে।
        return false;
      }
    }
    if (task == driveAutoBackupTaskName) {
      // due না হলে বা সফল হলে true; due কিন্তু ব্যর্থ হলে false
      // (কারণ শেষ চেষ্টায় সেভ হয়েছে) — backoff-এ আবার চেষ্টা।
      return DriveBackupService(ProfileStore()).autoBackupIfDue();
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

/// বাছা ব্যবধান অনুযায়ী লোকাল অটো ব্যাকআপের background কাজ
/// নিবন্ধন করে। বন্ধ থাকলে আগের নিবন্ধন বাতিল হয়। ইন্টারনেট
/// লাগে না — ফাইল ফোনের ভেতরেই তৈরি হয়, তাই network শর্ত
/// দেওয়া হয়নি। WorkManager-এর সময় হুবহু নয় (Android নিজে
/// ঠিক করে কখন চালাবে; Vivo-র battery সাশ্রয় দেরি করাতে পারে),
/// তাই অ্যাপ খোলার সময়ও due কিনা যাচাই হয়।
///
/// [settingsChanged] true শুধু Settings-এ ব্যবধান বদলালে:
/// তখন update দিয়ে নতুন ব্যবধান বসে। অ্যাপ খোলার সময় keep —
/// নইলে প্রতি অ্যাপ খোলায় পরের background ব্যাকআপের হিসাব
/// আবার ব্যবধানের শুরু থেকে গোনা হতো (আগের update-এ সেটাই
/// হতো: প্রতিদিন অ্যাপ খুললে background কাজ কখনোই সময় পেত না)।
Future<void> registerAutoBackupTask({bool settingsChanged = false}) async {
  final store = ProfileStore();
  final freq =
      AutoBackupFrequency.fromStorage(await store.autoBackupFrequency());
  // আগে due ব্যাকআপটা সেরে নিই: background নিবন্ধন কোনো কারণে
  // ব্যর্থ হলেও অ্যাপ খোলার ব্যাকআপটা আটকাবে না। ব্যর্থ হলে
  // কারণ শেষ চেষ্টায় সেভ থাকে (Settings-এ দেখা যাবে)।
  if (freq.interval != null) {
    try {
      await BackupService(store).runAutoBackupIfDue();
    } catch (_) {}
  }
  try {
    await Workmanager().initialize(callbackDispatcher);
    if (freq.interval == null) {
      await Workmanager().cancelByUniqueName(autoBackupUniqueName);
      return;
    }
    await Workmanager().registerPeriodicTask(
      autoBackupUniqueName,
      autoBackupTaskName,
      frequency: freq.interval!,
      existingWorkPolicy: settingsChanged
          ? ExistingPeriodicWorkPolicy.update
          : ExistingPeriodicWorkPolicy.keep,
      backoffPolicy: BackoffPolicy.exponential,
      backoffPolicyDelay: const Duration(minutes: 30),
    );
  } catch (e) {
    // নিবন্ধন ব্যর্থ হলেও চুপচাপ নয়: কারণ Settings-এ দেখা যাবে,
    // আর পরের অ্যাপ খোলায় আবার নিবন্ধনের চেষ্টা হবে।
    try {
      await store.saveAutoBackupAttempt(
          DateTime.now(), 'ব্যর্থ: background নিবন্ধন হয়নি: $e');
    } catch (_) {}
    rethrow;
  }
}

const driveAutoBackupUniqueName = 'jobhub-drive-auto-backup';
const driveAutoBackupTaskName = 'drive-auto-backup';

/// Drive অটো ব্যাকআপের background কাজ নিবন্ধন করে: বাছা
/// ব্যবধানে (১/৭/৩০ দিন) ইন্টারনেট থাকলে অ্যাপ বন্ধ থাকলেও
/// ব্যাকআপের চেষ্টা হবে। আগে Drive অটো ব্যাকআপ শুধু অ্যাপ
/// খুললেই হতো — অ্যাপ না খুললে ব্যাকআপ হতোই না।
/// বন্ধ থাকলে আগের নিবন্ধন বাতিল হয়।
/// [settingsChanged]-এর নিয়ম লোকাল ব্যাকআপের মতোই:
/// Settings-এ বদলালে update, অ্যাপ খোলায় keep।
Future<void> registerDriveAutoBackupTask(
    {bool settingsChanged = false}) async {
  final store = ProfileStore();
  try {
    await Workmanager().initialize(callbackDispatcher);
    if (!await store.driveAutoBackupEnabled()) {
      await Workmanager().cancelByUniqueName(driveAutoBackupUniqueName);
      return;
    }
    final days = await store.driveAutoBackupIntervalDays();
    await Workmanager().registerPeriodicTask(
      driveAutoBackupUniqueName,
      driveAutoBackupTaskName,
      frequency: Duration(days: days < 1 ? 1 : days),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: settingsChanged
          ? ExistingPeriodicWorkPolicy.update
          : ExistingPeriodicWorkPolicy.keep,
      backoffPolicy: BackoffPolicy.exponential,
      backoffPolicyDelay: const Duration(minutes: 30),
    );
  } catch (e) {
    try {
      await store.saveDriveBackupAttempt(
          DateTime.now(), 'ব্যর্থ: background নিবন্ধন হয়নি: $e');
    } catch (_) {}
    rethrow;
  }
}
