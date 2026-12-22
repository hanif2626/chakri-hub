import 'package:flutter_test/flutter_test.dart';
import 'package:jobhub/services/backup_service.dart';

void main() {
  group('AutoBackupFrequency', () {
    test('storage value থেকে ফেরত আসে, অজানা হলে বন্ধ', () {
      expect(AutoBackupFrequency.fromStorage('daily'),
          AutoBackupFrequency.daily);
      expect(AutoBackupFrequency.fromStorage('weekly'),
          AutoBackupFrequency.weekly);
      expect(AutoBackupFrequency.fromStorage('monthly'),
          AutoBackupFrequency.monthly);
      expect(AutoBackupFrequency.fromStorage(null),
          AutoBackupFrequency.off);
      expect(AutoBackupFrequency.fromStorage('bogus'),
          AutoBackupFrequency.off);
    });

    test('ব্যবধান: প্রতিদিন ১, সাপ্তাহিক ৭, মাসিক ৩০ দিন', () {
      expect(AutoBackupFrequency.daily.interval, const Duration(days: 1));
      expect(AutoBackupFrequency.weekly.interval, const Duration(days: 7));
      expect(AutoBackupFrequency.monthly.interval, const Duration(days: 30));
      expect(AutoBackupFrequency.off.interval, isNull);
    });

    test('due হিসাব: কখনো না হলে due, ব্যবধান পেরোলে due', () {
      final now = DateTime(2026, 12, 22, 20);
      expect(AutoBackupFrequency.daily.isDue(null, now), isTrue);
      expect(
          AutoBackupFrequency.daily
              .isDue(now.subtract(const Duration(hours: 23)), now),
          isFalse);
      expect(
          AutoBackupFrequency.daily
              .isDue(now.subtract(const Duration(days: 1)), now),
          isTrue);
      expect(
          AutoBackupFrequency.weekly
              .isDue(now.subtract(const Duration(days: 6)), now),
          isFalse);
      expect(
          AutoBackupFrequency.monthly
              .isDue(now.subtract(const Duration(days: 30)), now),
          isTrue);
      expect(AutoBackupFrequency.off.isDue(null, now), isFalse);
    });
  });
}
