import 'package:flutter/foundation.dart';
import 'models/models.dart';
import 'services/circular_check_service.dart';
import 'services/profile_store.dart';
import 'services/teletalk_service.dart';

export 'utils/bn.dart';

/// অ্যাপের মূল অবস্থা: প্রোফাইল, সার্কুলার, ট্র্যাকার, ডকুমেন্ট।
class AppController extends ChangeNotifier {
  final ProfileStore store = ProfileStore();
  late final TeletalkService teletalk = TeletalkService(store);

  List<ApplicantProfile> profiles = [];
  List<Circular> circulars = [];
  String? circularsNote;
  bool circularsLoading = true;
  Set<String> applied = {};
  Map<String, Map<String, dynamic>> payments = {};
  List<DocumentEntry> documents = [];
  bool circularNotifications = true;
  bool loaded = false;

  ApplicantProfile get defaultProfile {
    for (final p in profiles) {
      if (p.isDefault) return p;
    }
    return profiles.isNotEmpty
        ? profiles.first
        : ApplicantProfile(id: 'p1', isDefault: true);
  }

  Future<void> load() async {
    profiles = await store.loadProfiles();
    applied = await store.loadApplied();
    payments = await store.loadPayments();
    documents = await store.loadDocuments();
    circularNotifications = await store.circularNotificationsEnabled();
    loaded = true;
    notifyListeners();
    await refreshCirculars();
  }

  Future<void> setCircularNotifications(bool value) async {
    circularNotifications = value;
    await store.setCircularNotificationsEnabled(value);
    notifyListeners();
  }

  Future<void> refreshCirculars() async {
    circularsLoading = true;
    notifyListeners();
    final result = await teletalk.loadCirculars();
    circulars = result.circulars;
    circularsNote = result.note;
    circularsLoading = false;
    notifyListeners();
    if (result.note == null) {
      // লাইভ ডেটা এসেছে — ব্যবহারকারী অ্যাপেই দেখছেন, তাই নোটিফিকেশন
      // ছাড়াই "দেখা" তালিকা হালনাগাদ হয়।
      await CircularCheckService().processFetched(result.circulars, notify: false);
    }
  }

  Future<void> saveProfiles() async {
    await store.saveProfiles(profiles);
    notifyListeners();
  }

  Future<void> setDefaultProfile(String id) async {
    for (final p in profiles) {
      p.isDefault = p.id == id;
    }
    await saveProfiles();
  }

  Future<void> addProfile() async {
    profiles.add(ApplicantProfile(
      id: 'p${DateTime.now().millisecondsSinceEpoch}',
      profileName: 'প্রোফাইল ${profiles.length + 1}',
    ));
    await saveProfiles();
  }

  Future<void> deleteProfile(String id) async {
    if (profiles.length <= 1) return;
    profiles.removeWhere((p) => p.id == id);
    if (!profiles.any((p) => p.isDefault)) profiles.first.isDefault = true;
    await saveProfiles();
  }

  bool isApplied(String designationId) => applied.contains(designationId);

  Map<String, dynamic>? paymentOf(String designationId) =>
      payments[designationId];

  Future<void> savePayment(
      String designationId, Map<String, dynamic> record) async {
    payments = {...payments, designationId: record};
    await store.savePayments(payments);
    notifyListeners();
  }

  Future<void> setApplied(String designationId, bool value) async {
    if (value) {
      applied.add(designationId);
    } else {
      applied.remove(designationId);
    }
    await store.saveApplied(applied);
    notifyListeners();
  }

  Future<void> addDocument(DocumentEntry doc) async {
    documents = [...documents, doc];
    await store.saveDocuments(documents);
    notifyListeners();
  }

  Future<void> deleteDocument(String id) async {
    documents = documents.where((d) => d.id != id).toList();
    await store.saveDocuments(documents);
    notifyListeners();
  }
}
