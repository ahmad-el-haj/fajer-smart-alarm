import 'package:fajr_smart_alarm/models/app_location.dart';
import 'package:fajr_smart_alarm/models/app_settings.dart';
import 'package:fajr_smart_alarm/models/fajr_occurrence.dart';
import 'package:fajr_smart_alarm/services/fajr_window.dart';
import 'package:fajr_smart_alarm/services/schedule_gate.dart';
import 'package:flutter_test/flutter_test.dart';

const _beirut = AppLocation(
  latitude: 33.8938,
  longitude: 35.5018,
  cityLabel: 'بيروت',
  countryCode: 'LB',
  countryName: 'لبنان',
  source: LocationSource.bundledCity,
);

final _occurrences = const FajrWindow().upcoming(
  const AppSettings(
    location: _beirut,
    alarmEnabled: true,
    calculationMethod: CalculationMethodChoice.egyptian,
  ),
  DateTime(2026, 12, 13, 20),
);

const _enabled = AppSettings(location: _beirut, alarmEnabled: true);

ScheduleGateResult _evaluate({
  AppSettings settings = _enabled,
  List<FajrOccurrence>? occurrences,
  bool exactAlarmsGranted = true,
  bool isAndroid = true,
  bool isRinging = false,
}) {
  return ScheduleGate.evaluate(
    settings: settings,
    occurrences: occurrences ?? _occurrences,
    exactAlarmsGranted: exactAlarmsGranted,
    isAndroid: isAndroid,
    isRinging: isRinging,
  );
}

void main() {
  test('enabled alarm with a location and permissions is scheduled', () {
    expect(_evaluate(), ScheduleGateResult.schedule);
  });

  test('a ringing alarm blocks reconciliation', () {
    expect(_evaluate(isRinging: true), ScheduleGateResult.ringing);
  });

  test('a disabled alarm cancels the window', () {
    expect(
      _evaluate(settings: _enabled.copyWith(alarmEnabled: false)),
      ScheduleGateResult.disabled,
    );
  });

  test('missing exact-alarm permission is reported on Android', () {
    expect(
      _evaluate(exactAlarmsGranted: false),
      ScheduleGateResult.permissionMissing,
    );
    expect(
      _evaluate(exactAlarmsGranted: false, isAndroid: false),
      ScheduleGateResult.schedule,
    );
  });

  test('no location means nothing can be scheduled', () {
    expect(
      _evaluate(settings: _enabled.copyWith(clearLocation: true)),
      ScheduleGateResult.needsLocation,
    );
  });

  test('an empty window is treated like a missing location', () {
    expect(_evaluate(occurrences: const []), ScheduleGateResult.needsLocation);
  });
}
