import '../models/app_settings.dart';
import '../models/fajr_occurrence.dart';

enum ScheduleGateResult {
  schedule,
  ringing,
  disabled,
  needsLocation,
  permissionMissing,
}

/// Decides whether the alarm window may be (re)armed.
///
/// Kept pure and separate from [AlarmScheduler] so the enable/disable and
/// permission rules can be tested without platform channels.
class ScheduleGate {
  const ScheduleGate._();

  static ScheduleGateResult evaluate({
    required AppSettings settings,
    required List<FajrOccurrence> occurrences,
    required bool exactAlarmsGranted,
    required bool isAndroid,
    required bool isRinging,
  }) {
    if (isRinging) return ScheduleGateResult.ringing;
    if (!settings.alarmEnabled) return ScheduleGateResult.disabled;
    if (isAndroid && !exactAlarmsGranted) {
      return ScheduleGateResult.permissionMissing;
    }
    if (settings.location == null || occurrences.isEmpty) {
      return ScheduleGateResult.needsLocation;
    }
    return ScheduleGateResult.schedule;
  }
}
