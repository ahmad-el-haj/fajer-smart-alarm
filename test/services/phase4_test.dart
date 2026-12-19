import 'dart:async';

import 'package:alarm/alarm.dart';
import 'package:fajr_smart_alarm/data/alarm_log_repository.dart';
import 'package:fajr_smart_alarm/data/settings_repository.dart';
import 'package:fajr_smart_alarm/data/city_catalog.dart';
import 'package:fajr_smart_alarm/models/app_location.dart';
import 'package:fajr_smart_alarm/models/app_settings.dart';
import 'package:fajr_smart_alarm/models/schedule_plan.dart';
import 'package:fajr_smart_alarm/services/alarm_scheduler.dart';
import 'package:fajr_smart_alarm/services/alarm_session.dart';
import 'package:fajr_smart_alarm/services/fajr_window.dart';
import 'package:fajr_smart_alarm/services/location_service.dart';
import 'package:fajr_smart_alarm/services/place_search.dart';
import 'package:fajr_smart_alarm/services/prayer_time_service.dart';
import 'package:fajr_smart_alarm/services/schedule_gate.dart';
import 'package:fajr_smart_alarm/services/timetable.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as data;
import 'package:timezone/timezone.dart' as tz;

// Recorded-shape fixtures, not live requests or reference prayer times.
AppLocation town(String name, double lat, double lon, String zone) =>
    PlaceSearch.parse({'results': [
      {'name': name, 'latitude': lat, 'longitude': lon, 'feature_code': 'PPL',
        'timezone': zone, 'admin1': 'Region'},
    ]}).single;

void main() {
  data.initializeTimeZones();
  final beirut = CityCatalog.search('Beirut').first;
  final settings = AppSettings(location: beirut, alarmEnabled: true);
  final paris = CityCatalog.search('Paris').first;
  final lyon = town('Lyon', 45.764, 4.836, 'Europe/Paris');
  const window = FajrWindow();
  const service = PrayerTimeService();
  final day = DateTime.utc(2026, 12, 18);

  test('35 daily background ticks across year; no UI or duplicate slots', () {
    final armed = <int, ScheduledAlarmSlot>{};
    var saved = settings.toJson();
    final delivered = <int>{};
    for (var i = 0; i <= 35; i++) {
      final now = day.add(Duration(days: i, hours: 12));
      if (i > 0) {
        final due = armed.values.where((s) => s.scheduledFor.isBefore(now)).single;
        expect(delivered.add(due.scheduledFor.millisecondsSinceEpoch), isTrue);
        armed.remove(due.id);
      }
      // Lost OS slots at reboot and package replacement; preferences survive.
      final restore = i == 9 || i == 21;
      if (restore) armed.clear();
      final config = AppSettings.fromJson(saved);
      expect(config.alarmEnabled, isTrue);
      final dates = window.upcoming(config, now);
      final ids = AlarmScheduler.stableSlots(dates, armed.values.toList());
      SchedulePlan plan() => SchedulePlanner.build(
        occurrences: dates, existing: armed.values.toList(), windowSize: 7,
        idForSlot: (index) => ids[index], isManagedId: AlarmScheduler.isManagedId,
        signatureFor: (event, _) => event.cityLabel, now: now,
      );
      final delta = plan();
      expect(delta.schedules, hasLength(i == 0 || restore ? 7 : 1));
      for (final action in delta.schedules) {
        final event = action.occurrence!;
        armed[action.id] = ScheduledAlarmSlot(id: action.id,
            scheduledFor: event.fajr, signature: event.cityLabel);
      }
      expect(armed.length, 7);
      expect(armed.values.map((a) => a.scheduledFor.millisecondsSinceEpoch).toSet().length, 7);
      expect(plan().changed, isFalse);
      saved = config.toJson();
    }
    expect(delivered.length, 35);
  });

  for (final kind in ['challenge_completed', 'EXCUSED_DISMISSAL']) {
    test('$kind stops only this slot and preserves saved activation', () async {
      SharedPreferences.setMockInitialValues({});
      final store = await SettingsRepository.create();
      await store.save(settings);
      final logs = await AlarmLogRepository.create();
      final slots = List.generate(7, AlarmScheduler.idForSlot);
      final alarm = AlarmSettings(id: slots.first,
          dateTime: window.upcoming(settings, day).first.fajr,
          volumeSettings: VolumeSettings.fade(volume: 0.9,
              fadeDuration: const Duration(seconds: 8), volumeEnforced: true,
              showSystemUI: false),
          notificationSettings: const NotificationSettings(title: 'test', body: 'test'));
      final session = AlarmSession.forTest(logs, alarm, (id) async => slots.remove(id));
      addTearDown(session.dispose);
      expect(await session.stopActive(kind: kind, messageAr: 'test',
          reason: kind == 'EXCUSED_DISMISSAL' ? 'عذر اختباري' : null), isTrue);
      expect(logs.load().single.kind, kind);
      expect(slots, [1002, 1003, 1004, 1005, 1006, 1007]);
      expect(store.load().alarmEnabled, isTrue);
      expect(window.upcoming(store.load(), alarm.dateTime), hasLength(7));
    });
  }

  test('ringing, revoked, restored, explicitly disabled', () {
    ScheduleGateResult gate(AppSettings config, bool allowed, bool ringing) =>
        ScheduleGate.evaluate(settings: config, occurrences: window.upcoming(config, day),
            exactAlarmsGranted: allowed, isAndroid: true, isRinging: ringing);
    expect(gate(settings, false, true), ScheduleGateResult.ringing);
    expect(gate(settings, false, false), ScheduleGateResult.permissionMissing);
    expect(gate(settings, true, false), ScheduleGateResult.schedule);
    final off = AppSettings.fromJson(settings.copyWith(alarmEnabled: false).toJson());
    expect(gate(off, true, false), ScheduleGateResult.disabled);
  });

  test('offline towns, civil dates, high latitude and DST', () {
    for (final city in [beirut, CityCatalog.search('Sidon').first,
      CityCatalog.search('Tyre').first, paris, lyon, CityCatalog.search('London').first,
      CityCatalog.search('Riyadh').first, CityCatalog.search('Dubai').first,
      town('Berlin', 52.52, 13.405, 'Europe/Berlin'),
      town('Munich', 48.137, 11.575, 'Europe/Berlin'),
      town('Manchester', 53.48, -2.24, 'Europe/London'),
      town('Stockholm', 59.33, 18.07, 'Europe/Stockholm')]) {
      final config = AppSettings.fromJson(settings.copyWith(location: city).toJson());
      final date = DateTime.utc(2026, 6, 20);
      expect(civilDay(service.fajrForDate(config, date).fajr), date);
      expect(config.location!.zone, city.zone);
    }
    final config = settings.copyWith(location: paris);
    final spring = window.upcoming(config, DateTime.utc(2026, 3, 27, 12));
    expect(spring[0].fajr.timeZoneOffset.inHours, 1);
    expect(spring[1].fajr.timeZoneOffset.inHours, 2);
    final fall = window.upcoming(config, DateTime.utc(2026, 10, 23, 12));
    expect(fall[0].fajr.timeZoneOffset.inHours, 2);
    expect(fall[1].fajr.timeZoneOffset.inHours, 1);
    expect(service.fajrForDate(config, day).fajr.isAtSameMomentAs(
        service.fajrForDate(config.copyWith(location: lyon), day).fajr), isFalse);
    final original = tz.local;
    addTearDown(() => tz.setLocalLocation(original));
    tz.setLocalLocation(tz.getLocation('America/New_York'));
    expect(window.upcoming(config, DateTime.utc(2026, 3, 27, 12)).first.fajr
        .isAtSameMomentAs(spring.first.fajr), isTrue);
  });

  test('method and adjustment persist and change the next schedule', () {
    final config = settings.copyWith(calculationMethod: CalculationMethodChoice.karachi);
    final changed = AppSettings.fromJson(config.copyWith(adjustment: 6).toJson());
    expect(changed.calculationMethod, CalculationMethodChoice.karachi);
    expect(window.upcoming(changed, day).first.fajr.difference(
        window.upcoming(config, day).first.fajr).inMinutes, 6);
  });

  test('synthetic trusted cache: date, coverage, expiry and fallback', () {
    final reference = day.subtract(const Duration(days: 1));
    final estimate = service.fajrForDate(settings, day, now: reference).fajr;
    VerifiedDay fixture(DateTime expiry) => VerifiedDay(
      authority: 'TEST ONLY', source: 'fixture', version: 'test', coverage: beirut,
      method: settings.calculationMethod, validDay: day, expires: expiry,
      fajr: estimate.add(const Duration(minutes: 1)),
      sunrise: estimate.add(const Duration(minutes: 45)),
    );
    final valid = PrayerTimeService(verified: () => [fixture(day.add(const Duration(days: 1)))]);
    expect(valid.fajrForDate(settings, day, now: reference).source, contains('TEST ONLY'));
    expect(valid.fajrForDate(settings.copyWith(location: paris), day, now: reference).source,
        'تقدير فلكي');
    expect(valid.fajrForDate(settings, reference, now: reference).source, 'تقدير فلكي');
    for (final engine in [PrayerTimeService(verified: () => [fixture(reference)]),
      PrayerTimeService(verified: () => throw StateError('offline')), service]) {
      expect(engine.fajrForDate(settings, day, now: reference).fajr.isAtSameMomentAs(estimate), isTrue);
    }
  });

  test('GPS requests only when needed, then checks services', () async {
    var prompts = 0;
    Future<void> access(LocationPermission initial, LocationPermission response,
        {bool enabled = true}) => ensureGpsAccess(check: () async => initial,
          request: () async { prompts++; return response; }, enabled: () async => enabled);
    const denied = LocationPermission.denied;
    const granted = LocationPermission.whileInUse;
    const forever = LocationPermission.deniedForever;
    Matcher failure(LocationFailureKind kind) => throwsA(isA<LocationException>()
        .having((e) => e.kind, 'kind', kind));
    await access(denied, granted);
    await access(granted, denied);
    expect(prompts, 1);
    await expectLater(access(denied, denied), failure(LocationFailureKind.permissionDenied));
    await expectLater(access(denied, forever), failure(LocationFailureKind.permissionDeniedForever));
    await expectLater(access(forever, denied), failure(LocationFailureKind.permissionDeniedForever));
    await expectLater(access(granted, denied, enabled: false), failure(LocationFailureKind.servicesDisabled));
    expect(prompts, 3);
    expect(approximateFix(20, LocationAccuracyStatus.reduced), isTrue);
    expect(freshFix(day, day.add(const Duration(minutes: 5))), isFalse);
    expect(freshFix(day, day), isTrue);
    await expectLater(readFix<int>(() async => throw TimeoutException('fix')),
        failure(LocationFailureKind.timeout));
  });
}
