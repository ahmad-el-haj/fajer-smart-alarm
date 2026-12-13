import 'package:fajr_smart_alarm/data/city_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('offline country inference', () {
    test('Beirut coordinates resolve to Lebanon', () {
      expect(CityCatalog.nearestCountryCode(33.8938, 35.5018), 'LB');
      expect(CityCatalog.countryNameFor('lb'), 'لبنان');
    });

    test('a distant location does not get a misleading country', () {
      // Berlin is more than 250 km from every bundled city.
      expect(CityCatalog.nearestCountryCode(52.52, 13.405), isNull);
    });

    test('invalid coordinates are rejected', () {
      expect(CityCatalog.nearestCountryCode(double.nan, 35), isNull);
      expect(CityCatalog.nearestCountryCode(120, 35), isNull);
      expect(CityCatalog.nearestCountryCode(33.9, 200), isNull);
    });
  });

  group('search', () {
    test('finds a city by name and by country code', () {
      expect(
        CityCatalog.search('بيروت').map((city) => city.countryCode),
        contains('LB'),
      );
      expect(
        CityCatalog.search('SA').map((city) => city.cityLabel),
        containsAll(['الرياض', 'جدة']),
      );
    });

    test('an empty query returns the whole bundled catalog', () {
      expect(CityCatalog.search('  '), hasLength(CityCatalog.cities.length));
    });
  });
}
