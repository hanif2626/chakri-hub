import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:jobhub/services/backup_service.dart';
import 'package:jobhub/services/profile_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // path_provider-এর mock: import-এর ডকুমেন্ট অংশে লাগে।
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => '/tmp',
    );
  });

  test('Drive অ্যাকাউন্ট ও শেষ ব্যাকআপের তারিখ save/load হয়', () async {
    final store = ProfileStore();
    expect(await store.driveAccountEmail(), isNull);
    expect(await store.lastDriveBackupAt(), isNull);
    expect(await store.driveAutoBackupEnabled(), isFalse);

    await store.saveDriveAccountEmail('user@example.com');
    final at = DateTime(2026, 12, 24, 21, 30);
    await store.saveLastDriveBackupAt(at);
    await store.setDriveAutoBackupEnabled(true);

    expect(await store.driveAccountEmail(), 'user@example.com');
    expect(await store.lastDriveBackupAt(), at);
    expect(await store.driveAutoBackupEnabled(), isTrue);

    await store.saveDriveAccountEmail(null);
    expect(await store.driveAccountEmail(), isNull);
  });

  test('প্রতিদিন (১ দিন) ব্যবধান ও শেষ চেষ্টার ফলাফল save/load হয়',
      () async {
    final store = ProfileStore();
    // ডিফল্ট ব্যবধান প্রতিদিন (১) — Settings-এও প্রতিদিন বাছা যায়।
    expect(await store.driveAutoBackupIntervalDays(), 1);
    await store.setDriveAutoBackupIntervalDays(1);
    expect(await store.driveAutoBackupIntervalDays(), 1);

    expect((await store.driveBackupAttempt()).at, isNull);
    expect((await store.autoBackupAttempt()).at, isNull);
    final at = DateTime(2026, 12, 26, 20, 30);
    await store.saveDriveBackupAttempt(at, 'ব্যর্থ: পরীক্ষা');
    await store.saveAutoBackupAttempt(at, 'সফল ✅');
    final drive = await store.driveBackupAttempt();
    expect(drive.at, at);
    expect(drive.result, 'ব্যর্থ: পরীক্ষা');
    final local = await store.autoBackupAttempt();
    expect(local.at, at);
    expect(local.result, 'সফল ✅');
  });

  test('Drive থেকে আসা JSON importFromJson দিয়ে ফেরত আসে', () async {
    final store = ProfileStore();
    final backup = jsonEncode({
      'magic': 'jobhub-backup-v1',
      'exportedAt': '2026-12-24T21:00:00',
      'profiles': [],
      'applied': ['d1', 'd2'],
      'savedCirculars': ['c1'],
      'payments': {},
      'manualApplications': [],
      'documents': [],
    });
    final r = await BackupService(store).importFromJson(backup);
    expect(r.applications, 2);
    expect(await store.loadApplied(), {'d1', 'd2'});
    expect(await store.loadSavedCirculars(), {'c1'});
  });

  test('ভুল JSON হলে importFromJson error দেয়', () async {
    final store = ProfileStore();
    expect(
      () => BackupService(store).importFromJson('{"magic":"other"}'),
      throwsFormatException,
    );
  });
}
