import 'package:flutter_test/flutter_test.dart';
import 'package:jobhub/models/models.dart';
import 'package:jobhub/services/notification_service.dart';

void main() {
  test('circular payload: পরিচয়, প্রতিষ্ঠান ও পদ ID ঘুরে আসে', () {
    const circular = Circular(
      id: 'org-414',
      orgName: 'Tax Zone-8',
      orgNameBn: 'কর অঞ্চল-৮',
      designations: [
        Designation(id:'a',titleBn:'A',titleEn:'A',applyUrl:'',detailsUrl:'',primaryId:15671),
        Designation(id:'b',titleBn:'B',titleEn:'B',applyUrl:'',detailsUrl:'',primaryId:15666),
        Designation(id:'c',titleBn:'C',titleEn:'C',applyUrl:'',detailsUrl:''),
      ],
    );
    final payload = NotificationService.circularPayload(circular);
    final parsed = NotificationService.parseCircularPayload(payload);
    expect(parsed, isNotNull);
    expect(parsed!.id, 'org-414');
    expect(parsed.org, 'কর অঞ্চল-৮');
    expect(parsed.primaryIds, [15671, 15666]);
  });

  test('পুরনো circular:<id> payload-ও চলে', () {
    final parsed =
        NotificationService.parseCircularPayload('circular:org-9');
    expect(parsed?.id, 'org-9');
    expect(parsed?.primaryIds, isEmpty);
  });

  test('অন্য payload সার্কুলার নয়', () {
    expect(NotificationService.parseCircularPayload('home'), isNull);
    expect(NotificationService.parseCircularPayload('circulars'), isNull);
    expect(
        NotificationService.parseCircularPayload('tracker:admit'), isNull);
    expect(NotificationService.parseCircularPayload(null), isNull);
  });
}
