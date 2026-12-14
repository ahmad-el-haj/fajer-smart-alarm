import 'package:fajr_smart_alarm/data/alarm_log_repository.dart';
import 'package:fajr_smart_alarm/features/alarm/emergency_bypass.dart';
import 'package:fajr_smart_alarm/models/alarm_log.dart';
import 'package:fajr_smart_alarm/models/permission_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('walking requires both activity permission and a counter', () {
    for (final activity in [false, true]) {
      for (final counter in [false, true]) {
        final state = PermissionSnapshot(
          notifications: true,
          exactAlarms: true,
          fullScreenIntent: true,
          activityRecognition: activity,
          stepCounter: counter,
        );
        expect(state.readyForAlarm(walking: true), activity && counter);
        expect(state.readyForAlarm(walking: false), isFalse);
      }
    }
  });

  test('rejects blank, punctuation and repeated filler', () {
    for (final value in ['  ', '!!!', 'اااا']) {
      expect(validExcuse(value), isFalse);
    }
    expect(validExcuse('ألم في الركبة'), isTrue);
  });

  test('confirmation replaces pending and retries do not duplicate it', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = await AlarmLogRepository.create();
    final time = DateTime(2026, 12, 14, 5);
    AlarmLog entry(String kind) => AlarmLog(
      id: 'finish-12-123',
      createdAt: time,
      scheduledFor: time,
      kind: kind,
      messageAr: 'عذر',
      reason: 'ألم في الركبة',
    );
    await repo.add(entry('excuse_pending'));
    await Future.wait([
      repo.add(entry('EXCUSED_DISMISSAL')),
      repo.add(entry('EXCUSED_DISMISSAL')),
    ]);
    final saved = (await AlarmLogRepository.create()).load().single;
    expect(saved.kind, 'EXCUSED_DISMISSAL');
    expect(saved.reason, 'ألم في الركبة');
    expect(saved.scheduledFor, time);
  });
}
