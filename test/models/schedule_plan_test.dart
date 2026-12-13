import 'package:fajr_smart_alarm/models/app_location.dart';
import 'package:fajr_smart_alarm/models/app_settings.dart';
import 'package:fajr_smart_alarm/models/fajr_occurrence.dart';
import 'package:fajr_smart_alarm/models/schedule_plan.dart';
import 'package:fajr_smart_alarm/services/fajr_window.dart';
import 'package:flutter_test/flutter_test.dart';

const _beirut = AppLocation(
  latitude: 33.8938,
  longitude: 35.5018,
  cityLabel: 'بيروت',
  countryCode: 'LB',
  countryName: 'لبنان',
  source: LocationSource.bundledCity,
);

const _windowSize = 7;
const _firstId = 1001;

int _idForSlot(int slot) => _firstId + slot;

bool _isManaged(int id) => id >= _firstId && id < _firstId + _windowSize;

String _signature(FajrOccurrence occurrence, int slot) =>
    '${occurrence.fajr.millisecondsSinceEpoch}|${occurrence.cityLabel}|$slot';

AppSettings _settings({CalculationMethodChoice? method}) => AppSettings(
  location: _beirut,
  calculationMethod: method ?? CalculationMethodChoice.egyptian,
);

List<FajrOccurrence> _occurrences(DateTime now, {int days = 7}) {
  return const FajrWindow().upcoming(_settings(), now, days: days);
}

List<ScheduledAlarmSlot> _matching(List<FajrOccurrence> occurrences) {
  return [
    for (var slot = 0; slot < occurrences.length; slot++)
      ScheduledAlarmSlot(
        id: _idForSlot(slot),
        scheduledFor: occurrences[slot].fajr,
        signature: _signature(occurrences[slot], slot),
      ),
  ];
}

SchedulePlan _plan({
  required List<FajrOccurrence> occurrences,
  required List<ScheduledAlarmSlot> existing,
  DateTime? now,
}) {
  return SchedulePlanner.build(
    occurrences: occurrences,
    existing: existing,
    windowSize: _windowSize,
    idForSlot: _idForSlot,
    isManagedId: _isManaged,
    signatureFor: _signature,
    now: now ?? DateTime(2026, 12, 13, 20, 0),
  );
}

void main() {
  final now = DateTime(2026, 12, 13, 20, 0);

  group('duplicate prevention', () {
    test('an already matching window is kept untouched', () {
      final occurrences = _occurrences(now);
      final plan = _plan(
        occurrences: occurrences,
        existing: _matching(occurrences),
        now: now,
      );

      expect(plan.actions, hasLength(_windowSize));
      expect(plan.changed, isFalse);
      expect(plan.schedules, isEmpty);
      expect(plan.cancellations, isEmpty);
      expect(plan.daysScheduled, _windowSize);
    });

    test('the same alarm is never scheduled twice for one slot', () {
      final occurrences = _occurrences(now);
      final plan = _plan(
        occurrences: occurrences,
        existing: _matching(occurrences).sublist(0, 3),
        now: now,
      );

      final ids = plan.schedules.map((action) => action.id).toList();
      expect(ids.toSet().length, ids.length);
      expect(ids, [1004, 1005, 1006, 1007]);
    });
  });

  group('rolling renewal', () {
    test('a new day replaces every slot with the shifted window', () {
      final previous = _occurrences(now);
      final next = _occurrences(DateTime(2026, 12, 14, 20, 0));
      final plan = _plan(
        occurrences: next,
        existing: _matching(previous),
        now: DateTime(2026, 12, 14, 20, 0),
      );

      expect(plan.changed, isTrue);
      expect(plan.schedules, hasLength(_windowSize));
      expect(plan.cancellations, isEmpty);
    });

    test('stale slots outside a shorter window are cancelled', () {
      final occurrences = _occurrences(now, days: 5);
      final plan = _plan(
        occurrences: occurrences,
        existing: _matching(_occurrences(now)),
        now: now,
      );

      expect(plan.cancellations.map((action) => action.id).toList(), [
        1006,
        1007,
      ]);
    });
  });

  group('outdated and past alarms', () {
    test('a changed challenge configuration re-arms that slot', () {
      final occurrences = _occurrences(now);
      final existing = _matching(occurrences);
      existing[2] = ScheduledAlarmSlot(
        id: existing[2].id,
        scheduledFor: existing[2].scheduledFor,
        signature: 'outdated',
      );

      final plan = _plan(
        occurrences: occurrences,
        existing: existing,
        now: now,
      );

      expect(plan.schedules.map((action) => action.id), [1003]);
    });

    test('an occurrence that already passed is not scheduled', () {
      final occurrences = _occurrences(now);
      final plan = _plan(
        occurrences: occurrences,
        existing: const [],
        now: occurrences.first.fajr.add(const Duration(minutes: 1)),
      );

      expect(plan.schedules.any((action) => action.id == _firstId), isFalse);
    });

    test('unmanaged alarm ids are ignored', () {
      final occurrences = _occurrences(now);
      final plan = _plan(
        occurrences: occurrences,
        existing: [
          ..._matching(occurrences),
          ScheduledAlarmInfoHelper.foreign(42),
        ],
        now: now,
      );

      expect(plan.cancellations, isEmpty);
      expect(plan.changed, isFalse);
    });
  });

  group('location and time-zone changes', () {
    test('a different city signature re-arms the whole window', () {
      final occurrences = _occurrences(now);
      final existing = _matching(occurrences)
          .map(
            (slot) => ScheduledAlarmSlot(
              id: slot.id,
              scheduledFor: slot.scheduledFor,
              signature: '${slot.signature}|old-city',
            ),
          )
          .toList();

      final plan = _plan(
        occurrences: occurrences,
        existing: existing,
        now: now,
      );
      expect(plan.schedules, hasLength(_windowSize));
    });

    test('a time-zone shift re-arms because the instants changed', () {
      final occurrences = _occurrences(now);
      final shifted = occurrences
          .map(
            (occurrence) => FajrOccurrence(
              fajr: occurrence.fajr.add(const Duration(hours: 1)),
              cityLabel: occurrence.cityLabel,
              calculationMethod: occurrence.calculationMethod,
              isTomorrow: occurrence.isTomorrow,
            ),
          )
          .toList();

      final plan = _plan(
        occurrences: shifted,
        existing: _matching(occurrences),
        now: now,
      );
      expect(plan.schedules, hasLength(_windowSize));
    });
  });
}

/// Small helper kept at the bottom so the tests above read clearly.
abstract final class ScheduledAlarmInfoHelper {
  static ScheduledAlarmSlot foreign(int id) {
    return ScheduledAlarmSlot(
      id: id,
      scheduledFor: DateTime(2026, 12, 20, 5),
      signature: 'foreign',
    );
  }
}
