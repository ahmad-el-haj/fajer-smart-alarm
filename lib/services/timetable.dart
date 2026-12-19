import 'package:timezone/timezone.dart' as tz;

import '../models/app_location.dart';
import '../models/app_settings.dart';

DateTime atPlace(AppLocation place, DateTime instant) {
  if (place.zone.isEmpty) return instant.toLocal(); // legacy Phase 3 record
  return tz.TZDateTime.from(instant, tz.getLocation(place.zone));
}

DateTime civilDay(DateTime value) => DateTime.utc(value.year, value.month, value.day);

/// Only an app-integrated verifier may populate this cache. No public API or
/// user-provided JSON is treated as evidence of official provenance.
typedef VerifiedCache = Iterable<VerifiedDay> Function();

class VerifiedDay {
  const VerifiedDay({
    required this.authority, required this.source, required this.version,
    required this.coverage, required this.method, required this.validDay,
    required this.expires, required this.fajr, required this.sunrise,
  });
  final String authority, source, version;
  final AppLocation coverage;
  final CalculationMethodChoice method;
  final DateTime validDay, expires, fajr, sunrise;

  bool applies(AppSettings settings, DateTime day, DateTime now) {
    final place = settings.location!;
    return authority.trim().isNotEmpty && source.trim().isNotEmpty &&
        version.trim().isNotEmpty && method == settings.calculationMethod &&
        coverage.zone.isNotEmpty && coverage.zone == place.zone &&
        coverage.latitude == place.latitude && coverage.longitude == place.longitude &&
        expires.isAfter(now) && expires.isAfter(fajr.add(Duration(minutes: settings.adjustment))) && fajr.isBefore(sunrise) &&
        civilDay(validDay) == civilDay(day) &&
        civilDay(atPlace(place, fajr)) == civilDay(day) &&
        civilDay(atPlace(place, sunrise)) == civilDay(day);
  }
}
