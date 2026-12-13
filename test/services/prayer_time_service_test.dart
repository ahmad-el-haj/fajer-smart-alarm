import 'package:fajr_smart_alarm/models/app_location.dart';
import 'package:fajr_smart_alarm/models/app_settings.dart';
import 'package:fajr_smart_alarm/services/prayer_time_service.dart';
import 'package:flutter_test/flutter_test.dart';

const _cities = <String, AppLocation>{
  'بيروت': AppLocation(
    latitude: 33.8938,
    longitude: 35.5018,
    cityLabel: 'بيروت',
    countryCode: 'LB',
    countryName: 'لبنان',
    source: LocationSource.bundledCity,
  ),
  'القاهرة': AppLocation(
    latitude: 30.0444,
    longitude: 31.2357,
    cityLabel: 'القاهرة',
    countryCode: 'EG',
    countryName: 'مصر',
    source: LocationSource.bundledCity,
  ),
  'الرياض': AppLocation(
    latitude: 24.7136,
    longitude: 46.6753,
    cityLabel: 'الرياض',
    countryCode: 'SA',
    countryName: 'السعودية',
    source: LocationSource.bundledCity,
  ),
  'جاكرتا': AppLocation(
    latitude: -6.2088,
    longitude: 106.8456,
    cityLabel: 'جاكرتا',
    countryCode: 'ID',
    countryName: 'إندونيسيا',
    source: LocationSource.bundledCity,
  ),
  'ريكيافيك': AppLocation(
    latitude: 64.1466,
    longitude: -21.9426,
    cityLabel: 'ريكيافيك',
    countryCode: 'IS',
    countryName: 'آيسلندا',
    source: LocationSource.bundledCity,
  ),
};

AppSettings _settingsFor(
  AppLocation location, {
  CalculationMethodChoice method = CalculationMethodChoice.egyptian,
  MadhabChoice madhab = MadhabChoice.shafi,
}) {
  return AppSettings(
    location: location,
    calculationMethod: method,
    madhab: madhab,
  );
}

void main() {
  const service = PrayerTimeService();

  group('calculation methods offered in the UI', () {
    test('retired custom-angle option is not selectable', () {
      expect(
        CalculationMethodChoice.selectable,
        isNot(contains(CalculationMethodChoice.other)),
      );
      expect(CalculationMethodChoice.other.isSelectable, isFalse);
      for (final method in CalculationMethodChoice.selectable) {
        expect(method.isSelectable, isTrue);
      }
    });

    test('stored custom-angle value is sanitised, not loaded', () {
      expect(
        CalculationMethodChoice.fromStorage('other'),
        CalculationMethodChoice.muslimWorldLeague,
      );
      expect(
        CalculationMethodChoice.fromStorage('unknown-value'),
        CalculationMethodChoice.muslimWorldLeague,
      );
    });
  });

  group('Fajr validation', () {
    final dates = [
      DateTime(2026, 6, 21),
      DateTime(2026, 12, 21),
      DateTime(2027, 3, 21),
    ];

    for (final method in CalculationMethodChoice.selectable) {
      test('${method.storageKey} produces Fajr before sunrise', () {
        for (final city in _cities.values) {
          for (final date in dates) {
            final occurrence = service.fajrForDate(
              _settingsFor(city, method: method),
              date,
              now: date,
            );
            // The service throws when Fajr is not strictly before sunrise, so
            // reaching this point is the invariant. Sanity-check the clock too.
            expect(occurrence.fajr.hour, inInclusiveRange(0, 23));
            expect(occurrence.cityLabel, city.cityLabel);
          }
        }
      });
    }

    test('a custom-angle configuration is rejected instead of scheduled', () {
      final settings = _settingsFor(
        _cities['بيروت']!,
        method: CalculationMethodChoice.other,
      );
      expect(
        () => service.fajrForDate(settings, DateTime(2026, 12, 21)),
        throwsA(isA<PrayerTimeException>()),
      );
    });

    test('Hanafi madhab still yields a valid Fajr', () {
      final occurrence = service.fajrForDate(
        _settingsFor(_cities['بيروت']!, madhab: MadhabChoice.hanafi),
        DateTime(2026, 12, 21),
      );
      expect(occurrence.fajr, isNotNull);
    });
  });

  group('nextFajr', () {
    test('returns today when today\'s Fajr has not passed', () {
      final now = DateTime(2026, 12, 14, 1, 0);
      final occurrence = service.nextFajr(_settingsFor(_cities['بيروت']!), now);
      expect(occurrence, isNotNull);
      expect(occurrence!.fajr.isAfter(now), isTrue);
      expect(occurrence.isTomorrow, isFalse);
    });

    test('rolls to tomorrow once today\'s Fajr passed', () {
      final now = DateTime(2026, 12, 14, 23, 30);
      final occurrence = service.nextFajr(_settingsFor(_cities['بيروت']!), now);
      expect(occurrence, isNotNull);
      expect(occurrence!.fajr.isAfter(now), isTrue);
      expect(occurrence.isTomorrow, isTrue);
    });

    test('returns null without a location', () {
      expect(
        service.nextFajr(const AppSettings(), DateTime(2026, 12, 14)),
        isNull,
      );
    });
  });
}
