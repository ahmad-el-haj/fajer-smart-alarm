import 'dart:math' as math;

import '../models/app_location.dart';

/// Bundled coordinates keep manual city selection fully offline.
class CityCatalog {
  const CityCatalog._();

  static const cities = <AppLocation>[
    AppLocation(
      latitude: 33.8938,
      longitude: 35.5018,
      cityLabel: 'بيروت',
      countryCode: 'LB',
      countryName: 'لبنان',
      source: LocationSource.bundledCity,
    ),
    AppLocation(
      latitude: 33.5138,
      longitude: 36.2765,
      cityLabel: 'دمشق',
      countryCode: 'SY',
      countryName: 'سوريا',
      source: LocationSource.bundledCity,
    ),
    AppLocation(
      latitude: 31.9539,
      longitude: 35.9106,
      cityLabel: 'عمّان',
      countryCode: 'JO',
      countryName: 'الأردن',
      source: LocationSource.bundledCity,
    ),
    AppLocation(
      latitude: 31.7683,
      longitude: 35.2137,
      cityLabel: 'القدس',
      countryCode: 'PS',
      countryName: 'فلسطين',
      source: LocationSource.bundledCity,
    ),
    AppLocation(
      latitude: 30.0444,
      longitude: 31.2357,
      cityLabel: 'القاهرة',
      countryCode: 'EG',
      countryName: 'مصر',
      source: LocationSource.bundledCity,
    ),
    AppLocation(
      latitude: 33.3152,
      longitude: 44.3661,
      cityLabel: 'بغداد',
      countryCode: 'IQ',
      countryName: 'العراق',
      source: LocationSource.bundledCity,
    ),
    AppLocation(
      latitude: 24.7136,
      longitude: 46.6753,
      cityLabel: 'الرياض',
      countryCode: 'SA',
      countryName: 'السعودية',
      source: LocationSource.bundledCity,
    ),
    AppLocation(
      latitude: 21.4858,
      longitude: 39.1925,
      cityLabel: 'جدة',
      countryCode: 'SA',
      countryName: 'السعودية',
      source: LocationSource.bundledCity,
    ),
    AppLocation(
      latitude: 25.2048,
      longitude: 55.2708,
      cityLabel: 'دبي',
      countryCode: 'AE',
      countryName: 'الإمارات',
      source: LocationSource.bundledCity,
    ),
    AppLocation(
      latitude: 25.2854,
      longitude: 51.5310,
      cityLabel: 'الدوحة',
      countryCode: 'QA',
      countryName: 'قطر',
      source: LocationSource.bundledCity,
    ),
    AppLocation(
      latitude: 29.3759,
      longitude: 47.9774,
      cityLabel: 'الكويت',
      countryCode: 'KW',
      countryName: 'الكويت',
      source: LocationSource.bundledCity,
    ),
    AppLocation(
      latitude: 23.5880,
      longitude: 58.3829,
      cityLabel: 'مسقط',
      countryCode: 'OM',
      countryName: 'عُمان',
      source: LocationSource.bundledCity,
    ),
    AppLocation(
      latitude: 33.5731,
      longitude: -7.5898,
      cityLabel: 'الدار البيضاء',
      countryCode: 'MA',
      countryName: 'المغرب',
      source: LocationSource.bundledCity,
    ),
    AppLocation(
      latitude: 36.7538,
      longitude: 3.0588,
      cityLabel: 'الجزائر',
      countryCode: 'DZ',
      countryName: 'الجزائر',
      source: LocationSource.bundledCity,
    ),
    AppLocation(
      latitude: 36.8065,
      longitude: 10.1815,
      cityLabel: 'تونس',
      countryCode: 'TN',
      countryName: 'تونس',
      source: LocationSource.bundledCity,
    ),
    AppLocation(
      latitude: 32.8872,
      longitude: 13.1913,
      cityLabel: 'طرابلس',
      countryCode: 'LY',
      countryName: 'ليبيا',
      source: LocationSource.bundledCity,
    ),
    AppLocation(
      latitude: 15.5007,
      longitude: 32.5599,
      cityLabel: 'الخرطوم',
      countryCode: 'SD',
      countryName: 'السودان',
      source: LocationSource.bundledCity,
    ),
    AppLocation(
      latitude: 15.3694,
      longitude: 44.1910,
      cityLabel: 'صنعاء',
      countryCode: 'YE',
      countryName: 'اليمن',
      source: LocationSource.bundledCity,
    ),
    AppLocation(
      latitude: 41.0082,
      longitude: 28.9784,
      cityLabel: 'إسطنبول',
      countryCode: 'TR',
      countryName: 'تركيا',
      source: LocationSource.bundledCity,
    ),
    AppLocation(
      latitude: 51.5074,
      longitude: -0.1278,
      cityLabel: 'لندن',
      countryCode: 'GB',
      countryName: 'المملكة المتحدة',
      source: LocationSource.bundledCity,
    ),
    AppLocation(
      latitude: 48.8566,
      longitude: 2.3522,
      cityLabel: 'باريس',
      countryCode: 'FR',
      countryName: 'فرنسا',
      source: LocationSource.bundledCity,
    ),
    AppLocation(
      latitude: 40.7128,
      longitude: -74.0060,
      cityLabel: 'نيويورك',
      countryCode: 'US',
      countryName: 'الولايات المتحدة',
      source: LocationSource.bundledCity,
    ),
    AppLocation(
      latitude: 3.1390,
      longitude: 101.6869,
      cityLabel: 'كوالالمبور',
      countryCode: 'MY',
      countryName: 'ماليزيا',
      source: LocationSource.bundledCity,
    ),
  ];

  static List<AppLocation> search(String query) {
    final normalized = query.trim();
    if (normalized.isEmpty) return cities;
    return cities
        .where(
          (city) =>
              city.cityLabel.contains(normalized) ||
              city.countryName.contains(normalized) ||
              city.countryCode.toLowerCase() == normalized.toLowerCase(),
        )
        .toList(growable: false);
  }

  /// Maximum distance used when inferring a country from GPS coordinates.
  ///
  /// Beyond this radius the nearest bundled city is not a meaningful proxy for
  /// the user's country, so no country is inferred and the saved calculation
  /// method is left untouched.
  static const double maxInferenceDistanceKm = 250;

  /// Returns the country of the nearest bundled city, or null when the
  /// coordinates are not close enough to any of them.
  ///
  /// Used only to avoid an empty country code when reverse geocoding is
  /// unavailable; the user can always override the calculation method.
  static String? nearestCountryCode(double latitude, double longitude) {
    if (!latitude.isFinite || !longitude.isFinite) return null;
    if (latitude < -90 || latitude > 90) return null;
    if (longitude < -180 || longitude > 180) return null;

    AppLocation? nearest;
    var nearestDistance = double.infinity;
    for (final city in cities) {
      final distance = _distanceKm(
        latitude,
        longitude,
        city.latitude,
        city.longitude,
      );
      if (distance < nearestDistance) {
        nearestDistance = distance;
        nearest = city;
      }
    }
    if (nearest == null || nearestDistance > maxInferenceDistanceKm) {
      return null;
    }
    return nearest.countryCode;
  }

  static String? countryNameFor(String countryCode) {
    final normalized = countryCode.trim().toUpperCase();
    if (normalized.isEmpty) return null;
    for (final city in cities) {
      if (city.countryCode.toUpperCase() == normalized) {
        return city.countryName;
      }
    }
    return null;
  }

  static double _distanceKm(
    double latitude1,
    double longitude1,
    double latitude2,
    double longitude2,
  ) {
    const earthRadiusKm = 6371.0;
    final dLat = _toRadians(latitude2 - latitude1);
    final dLon = _toRadians(longitude2 - longitude1);
    final a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRadians(latitude1)) *
            math.cos(_toRadians(latitude2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return earthRadiusKm * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  static double _toRadians(double degrees) => degrees * math.pi / 180;
}
