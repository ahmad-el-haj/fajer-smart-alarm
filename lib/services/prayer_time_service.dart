import 'package:adhan/adhan.dart';

import '../models/app_location.dart';
import '../models/app_settings.dart';
import '../models/fajr_occurrence.dart';

class PrayerTimeService {
  const PrayerTimeService();

  FajrOccurrence? nextFajr(AppSettings settings, DateTime now) {
    final location = settings.location;
    if (location == null || !location.isValid) return null;

    final today = DateTime(now.year, now.month, now.day);
    final todayFajr = _fajrForDate(location, settings, today);
    if (todayFajr.isAfter(now)) {
      return FajrOccurrence(
        fajr: todayFajr,
        cityLabel: location.cityLabel,
        calculationMethod: settings.calculationMethod,
        isTomorrow: false,
      );
    }

    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final tomorrowFajr = _fajrForDate(location, settings, tomorrow);
    return FajrOccurrence(
      fajr: tomorrowFajr,
      cityLabel: location.cityLabel,
      calculationMethod: settings.calculationMethod,
      isTomorrow: true,
    );
  }

  DateTime _fajrForDate(
    AppLocation location,
    AppSettings settings,
    DateTime localDate,
  ) {
    final coordinates = Coordinates(location.latitude, location.longitude);
    final parameters = settings.calculationMethod.parameters();
    parameters.madhab = settings.madhab.adhanMadhab;

    // The Adhan safe-Fajr rules prevent impossible/NaN polar-twilight results.
    // Seventh-of-night is the less restrictive conservative fallback at high
    // latitudes; the method remains user-selectable.
    parameters.highLatitudeRule = location.latitude.abs() >= 48
        ? HighLatitudeRule.seventh_of_the_night
        : HighLatitudeRule.middle_of_the_night;

    final times = PrayerTimes(
      coordinates,
      DateComponents.from(localDate),
      parameters,
    );
    return times.fajr.toLocal();
  }
}
