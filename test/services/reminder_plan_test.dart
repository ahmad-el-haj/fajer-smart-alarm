import 'package:fajr_smart_alarm/models/app_settings.dart';
import 'package:fajr_smart_alarm/models/fajr_occurrence.dart';
import 'package:fajr_smart_alarm/services/reminder_plan.dart';
import 'package:flutter_test/flutter_test.dart';

FajrOccurrence _occurrence(DateTime fajr) {
  return FajrOccurrence(
    fajr: fajr,
    cityLabel: 'بيروت',
    calculationMethod: CalculationMethodChoice.egyptian,
    isTomorrow: false,
  );
}

void main() {
  group('pre-Fajr reminder', () {
    test('is ten minutes before the next Fajr', () {
      final now = DateTime(2026, 12, 14, 4, 0);
      final plan = ReminderPlan.forWindow([
        _occurrence(DateTime(2026, 12, 14, 5, 0)),
      ], now);

      expect(plan.shouldSchedule, isTrue);
      expect(plan.at, DateTime(2026, 12, 14, 4, 50));
    });

    test('moves to the next day when the reminder time already passed', () {
      final now = DateTime(2026, 12, 14, 4, 55);
      final plan = ReminderPlan.forWindow([
        _occurrence(DateTime(2026, 12, 14, 5, 0)),
        _occurrence(DateTime(2026, 12, 15, 5, 1)),
      ], now);

      expect(plan.shouldSchedule, isTrue);
      expect(plan.at, DateTime(2026, 12, 15, 4, 51));
    });

    test('an empty window schedules nothing', () {
      expect(
        ReminderPlan.forWindow(const [], DateTime(2026, 12, 14)).shouldSchedule,
        isFalse,
      );
    });
  });

  group('renewal nudge', () {
    test('fires two days before the window ends', () {
      final now = DateTime(2026, 12, 14, 4);
      final occurrences = [
        for (var day = 14; day <= 20; day++)
          _occurrence(DateTime(2026, 12, day, 5)),
      ];

      final at = RenewalNudgePlan.forWindow(occurrences, now);
      expect(at, DateTime(2026, 12, 18, 5));
    });

    test('stays quiet for a short window', () {
      expect(
        RenewalNudgePlan.forWindow([
          _occurrence(DateTime(2026, 12, 14, 5)),
        ], DateTime(2026, 12, 14, 4)),
        isNull,
      );
    });
  });
}
