import '../models/models.dart';
import 'notification_service.dart';
import 'profile_store.dart';
import 'teletalk_service.dart';

/// একটি সার্কুলারে নতুন (আগে দেখা হয়নি এমন) মিলে-যাওয়া পদ।
class NewCircularHit {
  final Circular circular;
  final List<Designation> newDesignations;
  const NewCircularHit(this.circular, this.newDesignations);
}

/// নতুন সার্কুলার শনাক্তকরণ।
///
/// যেকোনো নতুন সার্কুলার এলেই নোটিফিকেশন যাবে — শুধু প্রোফাইলের
/// লক্ষ্য পদের সাথে মিললেই নয়। (আগে personalized মিল ছাড়া
/// নোটিফিকেশন আসত না বলে বেশিরভাগ নতুন সার্কুলারই চুপচাপ
/// পেরিয়ে যেত।)
///
/// "দেখা" হিসাব পদের (designation) আইডি ধরে রাখা হয়, তাই একই
/// প্রতিষ্ঠানের সার্কুলারে নতুন পদ যোগ হলেও ধরা পড়ে। প্রথম চেকে সব
/// বর্তমান পদ baseline হিসেবে সেভ হয় — পুরনো সার্কুলারে নোটিফিকেশন আসে না।
class CircularCheckService {
  static const taskName = 'circularCheck';
  static const uniqueName = 'jobhub_circular_check';

  /// সব সার্কুলারের সব পদের আইডি।
  static Set<String> allDesignationIds(List<Circular> all) => {
        for (final c in all)
          for (final d in c.designations) d.id,
      };

  /// সব সার্কুলারের মধ্যে যেসব পদ আগে দেখা হয়নি।
  static List<NewCircularHit> detectNew(
    List<Circular> all,
    ApplicantProfile profile,
    Set<String> seenDesignationIds,
  ) {
    final hits = <NewCircularHit>[];
    for (final c in all) {
      final fresh = c.designations
          .where((d) => !seenDesignationIds.contains(d.id))
          .toList();
      if (fresh.isNotEmpty) hits.add(NewCircularHit(c, fresh));
    }
    return hits;
  }

  static ApplicantProfile _defaultProfile(List<ApplicantProfile> profiles) {
    for (final p in profiles) {
      if (p.isDefault) return p;
    }
    return profiles.first;
  }

  /// লাইভ থেকে আনা সার্কুলার প্রসেস করে: নতুন সার্কুলার থাকলে ফেরত দেয়,
  /// [notify] সত্য হলে (ও সেটিংসে চালু থাকলে) নোটিফিকেশন দেখায়।
  /// "দেখা" তালিকা সবসময় হালনাগাদ হয় — অ্যাপ খোলা অবস্থায় সার্কুলার
  /// দেখে ফেললে পরে আর নোটিফিকেশন আসবে না।
  Future<List<NewCircularHit>> processFetched(
    List<Circular> live, {
    required bool notify,
  }) async {
    final store = ProfileStore();
    final currentIds = allDesignationIds(live);

    if (!await store.isSeenInitialized()) {
      await store.saveSeenDesignationIds(currentIds);
      await store.setSeenInitialized();
      return const [];
    }

    final seen = await store.loadSeenDesignationIds();
    final profile = _defaultProfile(await store.loadProfiles());
    final hits = detectNew(live, profile, seen);

    // seen তালিকা notification সফলভাবে দেখানোর পরেই save হয়।
    // আগে save হয়ে যেত বলে notification ব্যর্থ হলে (icon বাদ
    // পড়ার ঘটনা) ওই সার্কুলারের খবর চিরতরে হারিয়ে যেত।
    if (notify &&
        hits.isNotEmpty &&
        await store.circularNotificationsEnabled()) {
      await NotificationService.showHits(hits);
    }
    var newSeen = {...seen, ...currentIds};
    if (newSeen.length > 5000) newSeen = currentIds;
    await store.saveSeenDesignationIds(newSeen);
    return hits;
  }

  /// লাইভ সার্ভার থেকে এনে চেক করে। নেটওয়ার্ক ব্যর্থ হলে কিছুই হয় না
  /// (cache ডেটা থেকে নোটিফিকেশন আসে না)।
  Future<List<NewCircularHit>> checkNow({required bool notify}) async {
    final store = ProfileStore();
    final live = await TeletalkService(store).fetchLiveCirculars();
    if (live == null) return const [];
    await store.saveCircularsCache(live);
    await store.saveLastFullCheckAt(DateTime.now());
    return processFetched(live, notify: notify);
  }

  /// Background চেক (অ্যাপ বন্ধ থাকলেও প্রতি ঘণ্টায়)।
  ///
  /// আগে প্রতিবার সব পেজ নামানো হতো — ধীর নেটে ব্যর্থ হয়ে ওই
  /// রাউন্ডের নোটিফিকেশন চুপচাপ মিস যেত। এখন আগে হালকা probe
  /// (শুধু প্রথম পেজ): মোট সংখ্যা আগের মতোই থাকলে ও প্রথম পেজে
  /// নতুন পদ না থাকলে পূর্ণ তালিকা নামানোই হয় না। বদল থাকলে
  /// (বা দিনে অন্তত একবার) পূর্ণ চেক হয়।
  ///
  /// ফেরত false মানে নেটওয়ার্ক ব্যর্থ — WorkManager backoff দিয়ে
  /// আবার চেষ্টা করবে, পরের ঘণ্টা পর্যন্ত অপেক্ষা নয়।
  Future<bool> checkBackground() async {
    final store = ProfileStore();
    final service = TeletalkService(store);
    // background কাজ সত্যিই চলেছে কিনা Settings-এ দেখানোর জন্য।
    await store.saveLastBackgroundCheckAt(DateTime.now());

    // ধীর নেটে একবার ব্যর্থ হলেই হাল ছাড়া নয় — অল্প ব্যবধানে retry।
    ({int total, Set<String> firstPageIds})? probe;
    for (var attempt = 0; attempt < 3 && probe == null; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(Duration(seconds: attempt * 5));
      }
      probe = await service.fetchCircularProbe();
    }
    if (probe == null) return false;

    final seenInitialized = await store.isSeenInitialized();
    final lastTotal = await store.loadLastCircularTotal();
    final lastFull = await store.loadLastFullCheckAt();
    final fullDue = lastFull == null ||
        DateTime.now().difference(lastFull) > const Duration(hours: 20);

    if (seenInitialized && !fullDue && lastTotal == probe.total) {
      final seen = await store.loadSeenDesignationIds();
      if (probe.firstPageIds.every(seen.contains)) {
        // কিছু বদলায়নি — হালকা চেকেই শেষ।
        return true;
      }
    }

    final live = await service.fetchLiveCirculars();
    if (live == null) return false;
    await store.saveCircularsCache(live);
    await store.saveLastCircularTotal(probe.total);
    await store.saveLastFullCheckAt(DateTime.now());
    await processFetched(live, notify: true);
    return true;
  }
}
