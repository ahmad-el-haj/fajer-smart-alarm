import 'package:fajr_smart_alarm/models/app_location.dart';
import 'package:fajr_smart_alarm/models/app_settings.dart';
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

AppSettings get _settings => const AppSettings(
  location: _beirut,
  calculationMethod: CalculationMethodChoice.egyptian,
);

void main() {
  const window = FajrWindow();

  test('produces seven consecutive days starting tomorrow evening', () {
    final now = DateTime(2026, 12, 13, 20, 0);
    final occurrences = window.upcoming(_settings, now);

    expect(occurrences, hasLength(7));
    for (var index = 1; index < occurrences.length; index++) {
      expect(
        occurrences[index].fajr.isAfter(occurrences[index - 1].fajr),
        isTrue,
        reason: 'days must be strictly increasing',
      );
      expect(
        DateTime(
          occurrences[index].fajr.year,
          occurrences[index].fajr.month,
          occurrences[index].fajr.day,
        ),
        isNot(
          DateTime(
            occurrences[index - 1].fajr.year,
            occurrences[index - 1].fajr.month,
            occurrences[index - 1].fajr.day,
          ),
        ),
      );
    }
    expect(occurrences.first.fajr.day, 14);
    expect(occurrences.last.fajr.day, 20);
    expect(
      occurrences.first.fajr.isAfter(now.add(FajrWindow.minimumLeadTime)),
      isTrue,
    );
  });

  test('includes today when today\'s Fajr is still ahead', () {
    final now = DateTime(2026, 12, 14, 1, 0);
    final occurrences = window.upcoming(_settings, now);
    expect(occurrences, hasLength(7));
    expect(occurrences.first.fajr.day, 14);
    expect(occurrences.first.isTomorrow, isFalse);
    expect(occurrences[1].isTomorrow, isTrue);
  });

  test('slides forward as time passes (rolling renewal)', () {
    final first = window.upcoming(_settings, DateTime(2026, 12, 13, 20, 0));
    final later = window.upcoming(_settings, DateTime(2026, 12, 14, 20, 0));

    expect(first.last.fajr.day, 20);
    expect(later.last.fajr.day, 21);
    expect(later.first.fajr.isAfter(first.first.fajr), isTrue);
  });

  test('returns an empty window without a location', () {
    expect(
      window.upcoming(const AppSettings(), DateTime(2026, 12, 13)),
      isEmpty,
    );
  });

  test('never returns an occurrence inside the lead time', () {
    final now = DateTime(2026, 12, 14, 4, 59);
    final occurrences = window.upcoming(_settings, now);
    for (final occurrence in occurrences) {
      expect(
        occurrence.fajr.isAfter(now.add(FajrWindow.minimumLeadTime)),
        isTrue,
      );
    }
  });
}
