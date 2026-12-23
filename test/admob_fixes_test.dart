import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:jobhub/models/models.dart';
import 'package:jobhub/screens/policy_screen.dart';
import 'package:jobhub/services/profile_store.dart';
import 'package:jobhub/services/teletalk_service.dart';

Circular _circular(String id, DateTime deadline) => Circular(
      id: id,
      orgName: 'Org $id',
      orgNameBn: 'প্রতিষ্ঠান $id',
      deadline: deadline,
      designations: const [
        Designation(
            id: 'd1',
            titleBn: 'পদ',
            titleEn: 'Post',
            applyUrl: '',
            detailsUrl: ''),
      ],
    );

void main() {
  testWidgets('first-open policy needs read + accept', (tester) async {
    var accepted = false;
    await tester.pumpWidget(MaterialApp(
      home: PolicyScreen(onAccept: () async => accepted = true),
    ));
    expect(find.text('সরকারি অ্যাপ নয়'), findsOneWidget);
    expect(find.textContaining('Teletalk AllJobs'), findsWidgets);
    await tester.scrollUntilVisible(
      find.textContaining('এটি Job Hub-এর সহায়তা সেবা'),
      120,
    );
    expect(
      find.textContaining('এটি Job Hub-এর সহায়তা সেবা'),
      findsOneWidget,
    );
    // টিক না দিলে শুরু বাটন বন্ধ।
    final start = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'সম্মতি দিয়ে শুরু করুন'),
    );
    expect(start.onPressed, isNull);
    // সম্মত না হলে বার্তা।
    await tester.tap(find.text('সম্মত নই'));
    await tester.pump();
    expect(find.textContaining('সম্মতি ছাড়া অ্যাপ ব্যবহার করা যাবে না'),
        findsOneWidget);
    expect(accepted, isFalse);
    // টিক দিয়ে accept করলেই ভেতরে যাওয়া যাবে।
    await tester.tap(find.text('আমি নীতিগুলো পড়েছি ও সম্মত আছি'));
    await tester.pump();
    await tester.tap(find.text('সম্মতি দিয়ে শুরু করুন'));
    await tester.pump();
    expect(accepted, isTrue);
  });

  test('deadline day count works from stored date (offline)', () {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    expect(_circular('a', today).daysLeft, 0);
    expect(_circular('b', today.add(const Duration(days: 5))).daysLeft, 5);
    expect(
        _circular('c', today.subtract(const Duration(days: 1))).isExpired,
        isTrue);
  });

  test('offline with no cache returns empty, never sample circulars',
      () async {
    SharedPreferences.setMockInitialValues({});
    final result = await TeletalkService(ProfileStore()).loadCirculars();
    expect(result.circulars, isEmpty);
    expect(result.offline, isTrue);
  });

  test('offline cache drops expired circulars, keeps deadline count',
      () async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final cache = [
      _circular('old', today.subtract(const Duration(days: 2))),
      _circular('live', today.add(const Duration(days: 3))),
    ];
    SharedPreferences.setMockInitialValues({
      'circulars_cache_v1':
          jsonEncode(cache.map((c) => c.toJson()).toList()),
      'circulars_cache_at_v1': now.millisecondsSinceEpoch,
    });
    final result = await TeletalkService(ProfileStore()).loadCirculars();
    expect(result.offline, isTrue);
    expect(result.circulars.map((c) => c.id), ['live']);
    expect(result.circulars.single.daysLeft, 3);
    expect(result.note, contains('ইন্টারনেট নেই — শেষ update:'));
  });

  test('policy acceptance is stored with version', () async {
    SharedPreferences.setMockInitialValues({});
    final store = ProfileStore();
    expect(await store.acceptedPolicyVersion(), 0);
    await store.acceptPolicy(policyVersion);
    expect(await store.acceptedPolicyVersion(), policyVersion);
  });
}
