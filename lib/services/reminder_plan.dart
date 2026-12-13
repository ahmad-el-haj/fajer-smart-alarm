import '../models/fajr_occurrence.dart';

/// Chooses which Fajr the pre-Fajr reminder belongs to.
///
/// The reminder is always ten minutes before a Fajr that has not happened yet,
/// so enabling the toggle between the reminder time and Fajr moves the reminder
/// to the following day instead of silently doing nothing.
class ReminderPlan {
  const ReminderPlan({this.at, this.occurrence});

  static const Duration lead = Duration(minutes: 10);

  final DateTime? at;
  final FajrOccurrence? occurrence;

  bool get shouldSchedule => at != null && occurrence != null;

  static ReminderPlan forWindow(
    List<FajrOccurrence> occurrences,
    DateTime now,
  ) {
    for (final occurrence in occurrences) {
      final at = occurrence.fajr.subtract(lead);
      if (at.isAfter(now)) {
        return ReminderPlan(at: at, occurrence: occurrence);
      }
    }
    return const ReminderPlan();
  }
}

/// Chooses when to nudge the user to reopen the app near the end of the armed
/// window.
///
/// The nudge is the last-resort renewal path when the daily alarm no longer
/// opens the app (for example, full-screen notifications were revoked). It is
/// scheduled two days before the window ends, and every successful replenish
/// pushes it back again, so it never fires while the window is healthy.
class RenewalNudgePlan {
  const RenewalNudgePlan._();

  static const Duration leadBeforeWindowEnd = Duration(days: 2);

  static DateTime? forWindow(List<FajrOccurrence> occurrences, DateTime now) {
    if (occurrences.length < 3) return null;
    final at = occurrences.last.fajr.subtract(leadBeforeWindowEnd);
    return at.isAfter(now) ? at : null;
  }
}
