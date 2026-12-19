import 'package:adhan/adhan.dart';

import '../models/app_settings.dart';
import '../models/fajr_occurrence.dart';
import 'timetable.dart';

/// Raised when the selected location and calculation settings cannot produce a
/// valid Fajr (for example a Fajr that falls after sunrise).
class PrayerTimeException implements Exception {
  const PrayerTimeException(this.reason);

  final String reason;

  String get messageAr => reason == 'invalid_adjustment'
      ? 'التعديل يتجاوز يوم الفجر أو وقت الشروق. راجع الدقائق والتوقيت.'
      : 'تعذّر حساب موعد فجر صالح لهذا الموقع وطريقة الحساب. جرّب طريقة حساب أخرى.';
}

class PrayerTimeService {
  const PrayerTimeService({this.verified});
  final VerifiedCache? verified;

  FajrOccurrence? nextFajr(AppSettings settings, DateTime now) {
    final location = settings.location;
    if (location == null || !location.isValid) return null;

    final today = civilDay(atPlace(location, now));
    final todayFajr = fajrForDate(settings, today, now: now);
    if (todayFajr.fajr.isAfter(now)) return todayFajr;

    final tomorrow = today.add(const Duration(days: 1));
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

    final reference = now ?? DateTime.now();
    final requested = civilDay(localDate);
    final today = civilDay(atPlace(location, reference));
    FajrOccurrence result(DateTime time, DateTime sunrise, String source) {
      final adjusted = atPlace(location, time.toUtc().add(Duration(minutes: settings.adjustment)));
      if (!adjusted.isBefore(sunrise) ||
          (location.zone.isNotEmpty && civilDay(adjusted) != requested)) {
        throw const PrayerTimeException('invalid_adjustment');
      }
      return FajrOccurrence(fajr: adjusted, cityLabel: location.cityLabel,
          calculationMethod: settings.calculationMethod, source: source,
          isTomorrow: requested.isAfter(today));
    }

    VerifiedDay? entry;
    try {
      for (final row in verified?.call() ?? const <VerifiedDay>[]) {
        if (row.applies(settings, requested, reference)) {
          entry = row;
          break;
        }
      }
    } on Object {
      // Cache unavailable: fall through to the user's local method.
    }
    if (entry != null) {
      return result(entry.fajr, entry.sunrise, 'رسمي: ${entry.authority} · ${entry.source}');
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

    late PrayerTimes times;
    try {
      PrayerTimes compute(DateTime date) => PrayerTimes.utc(
          coordinates, DateComponents.from(date), parameters);
      times = compute(requested);
      if (location.zone.isNotEmpty) {
        // Civil and solar dates can differ across the international date line.
        final actual = civilDay(atPlace(location, times.sunrise));
        if (actual != requested) times = compute(requested.add(requested.difference(actual)));
        if (civilDay(atPlace(location, times.sunrise)) != requested) {
          throw const PrayerTimeException('date_mismatch');
        }
      }
    } on Object {
      // Never let a library-level calculation failure surface as a raw Dart
      // exception; the caller shows a clear Arabic message instead.
      throw const PrayerTimeException('calculation_failed');
    }
    if (!times.fajr.isBefore(times.sunrise)) {
      throw const PrayerTimeException('fajr_after_sunrise');
    }
    return result(times.fajr, times.sunrise, 'تقدير فلكي');
  }
}
