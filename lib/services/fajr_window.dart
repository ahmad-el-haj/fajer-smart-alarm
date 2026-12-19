import '../models/app_settings.dart';
import '../models/fajr_occurrence.dart';
import 'prayer_time_service.dart';
import 'timetable.dart';

/// Builds the rolling sequence of upcoming Fajr times used by the alarm window.
///
/// The window always starts with the next Fajr that is at least
/// [minimumLeadTime] away, so an alarm that is about to sound — or one whose
/// time has just passed — is never scheduled for "now".
class FajrWindow {
  const FajrWindow({this.service = const PrayerTimeService()});

  final PrayerTimeService service;

  /// Number of days armed at once. Renewal slides this window forward.
  static const int defaultDays = 7;

  /// A schedule closer than this to the current moment is skipped, because
  /// arming an alarm a few seconds before it is due is unreliable.
  static const Duration minimumLeadTime = Duration(seconds: 90);

  /// Extra days to search so the window can still be filled when today's Fajr
  /// has already passed.
  static const int _searchPadding = 3;

  /// Returns up to [days] future occurrences, chronological and unique by day.
  ///
  /// Throws [PrayerTimeException] when the selected location and calculation
  /// settings cannot produce a Fajr before sunrise.
  List<FajrOccurrence> upcoming(
    AppSettings settings,
    DateTime now, {
    int days = defaultDays,
  }) {
    final location = settings.location;
    if (location == null || !location.isValid) return const [];

    final occurrences = <FajrOccurrence>[];
    final today = civilDay(atPlace(location, now));
    final limit = days + _searchPadding;

    for (
      var offset = 0;
      offset < limit && occurrences.length < days;
      offset++
    ) {
      final date = today.add(Duration(days: offset));
      final FajrOccurrence occurrence;
      try {
        occurrence = service.fajrForDate(settings, date, now: now);
      } on PrayerTimeException {
        // A future polar day must not erase the earlier valid mornings.
        if (occurrences.isEmpty) rethrow;
        break;
      }
      if (!occurrence.fajr.isAfter(now.add(minimumLeadTime))) continue;
      occurrences.add(occurrence);
    }

    return List<FajrOccurrence>.unmodifiable(occurrences);
  }
}
