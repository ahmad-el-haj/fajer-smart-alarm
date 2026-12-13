import 'package:adhan/adhan.dart';

import '../models/app_settings.dart';
import '../models/fajr_occurrence.dart';

/// Raised when the selected location and calculation settings cannot produce a
/// valid Fajr (for example a Fajr that falls after sunrise).
class PrayerTimeException implements Exception {
  const PrayerTimeException(this.reason);

  final String reason;

  String get messageAr =>
      'تعذّر حساب موعد فجر صالح لهذا الموقع وطريقة الحساب. جرّب طريقة حساب أخرى.';
}

class PrayerTimeService {
  const PrayerTimeService();

  FajrOccurrence? nextFajr(AppSettings settings, DateTime now) {
    final location = settings.location;
    if (location == null || !location.isValid) return null;

    final today = DateTime(now.year, now.month, now.day);
    final todayFajr = fajrForDate(settings, today, now: now);
    if (todayFajr.fajr.isAfter(now)) return todayFajr;

    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    return fajrForDate(settings, tomorrow, now: now);
  }

  /// Calculates Fajr for [localDate] and rejects results at or after sunrise.
  ///
  /// A custom-angle configuration that is missing its angle makes the library
  /// treat the angle as zero, which places "Fajr" after sunrise. Returning that
  /// value would schedule the alarm after the prayer window had already ended,
  /// so it is treated as an error instead of being silently accepted.
  FajrOccurrence fajrForDate(
    AppSettings settings,
    DateTime localDate, {
    DateTime? now,
  }) {
    final location = settings.location;
    if (location == null || !location.isValid) {
      throw const PrayerTimeException('missing_location');
    }

    final coordinates = Coordinates(location.latitude, location.longitude);
    final parameters = settings.calculationMethod.parameters();
    parameters.madhab = settings.madhab.adhanMadhab;

    // Adhan computes every prayer in one pass and some methods (for example
    // Tehran) use a maghrib angle that becomes NaN near the poles in summer.
    // Only Fajr (and sunrise, for validation) is used here, so the unused
    // maghrib angle is cleared to keep the calculation finite without changing
    // Fajr or the user's selected method.
    parameters.maghribAngle = null;

    // The Adhan safe-Fajr rules prevent impossible/NaN polar-twilight results.
    // Seventh-of-night is the less restrictive conservative fallback at high
    // latitudes; the method remains user-selectable.
    parameters.highLatitudeRule = location.latitude.abs() >= 48
        ? HighLatitudeRule.seventh_of_the_night
        : HighLatitudeRule.middle_of_the_night;

    final PrayerTimes times;
    try {
      times = PrayerTimes(
        coordinates,
        DateComponents.from(localDate),
        parameters,
      );
    } on Object {
      // Never let a library-level calculation failure surface as a raw Dart
      // exception; the caller shows a clear Arabic message instead.
      throw const PrayerTimeException('calculation_failed');
    }
    final fajr = times.fajr.toLocal();
    final sunrise = times.sunrise.toLocal();

    if (!fajr.isBefore(sunrise)) {
      throw const PrayerTimeException('fajr_after_sunrise');
    }

    final reference = now ?? DateTime.now();
    final today = DateTime(reference.year, reference.month, reference.day);
    final requested = DateTime(localDate.year, localDate.month, localDate.day);
    return FajrOccurrence(
      fajr: fajr,
      cityLabel: location.cityLabel,
      calculationMethod: settings.calculationMethod,
      isTomorrow: requested != today,
    );
  }
}
