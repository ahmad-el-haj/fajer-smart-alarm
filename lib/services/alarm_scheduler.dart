// ignore_for_file: prefer_initializing_formals
import 'dart:async';
import 'dart:io';

import 'package:alarm/alarm.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

import '../data/alarm_log_repository.dart';
import '../models/alarm_log.dart';
import '../models/alarm_payload.dart';
import '../models/app_settings.dart';
import '../models/fajr_occurrence.dart';
import '../models/schedule_plan.dart';
import '../utils/formatting.dart';
import 'notification_service.dart';
import 'reminder_plan.dart';
import 'schedule_gate.dart';

enum ScheduleHealth {
  idle,
  scheduling,
  scheduled,
  disabled,
  needsLocation,
  permissionMissing,
  ringing,
  failed,
}

@immutable
class ScheduleStatus {
  const ScheduleStatus(this.health, this.message, {this.warning});

  final ScheduleHealth health;
  final String message;
  final String? warning;
}

class AlarmScheduler {
  AlarmScheduler({
    required AlarmLogRepository logs,
    required NotificationService notifications,
  }) : _logs = logs,
       _notifications = notifications;

  final AlarmLogRepository _logs;
  final NotificationService _notifications;

  /// Slots 1001..1007 hold the rolling seven-day window.
  static const int firstWindowId = 1001;
  static const int windowSize = 7;
  static const int mainAlarmId = firstWindowId;

  static int idForSlot(int slot) => firstWindowId + slot;

  // Keep the six overlapping dates in place; recycle only the expired slot.
  static List<int> stableSlots(List<FajrOccurrence> dates, List<ScheduledAlarmSlot> existing) {
    final free = List<int>.generate(windowSize, idForSlot);
    final ids = List<int>.filled(dates.length, -1);
    for (var i = 0; i < dates.length; i++) {
      for (final slot in existing) {
        if (slot.scheduledFor.isAtSameMomentAs(dates[i].fajr) && free.remove(slot.id)) {
          ids[i] = slot.id;
          break;
        }
      }
    }
    return [for (final id in ids) id == -1 ? free.removeAt(0) : id];
  }

  static bool isManagedId(int id) =>
      id >= firstWindowId && id < firstWindowId + windowSize;

  final ValueNotifier<ScheduleStatus> status = ValueNotifier<ScheduleStatus>(
    const ScheduleStatus(ScheduleHealth.idle, ''),
  );

  Future<void> _queue = Future<void>.value();
  String? _lastFailureSignature;

  /// Reconciles the seven-day window with the alarms armed on the device.
  Future<ScheduleStatus> reconcile({
    required AppSettings settings,
    required List<FajrOccurrence> occurrences,
    bool restore = false,
  }) {
    return _serialized(() async {
      _setStatus(
        const ScheduleStatus(
          ScheduleHealth.scheduling,
          'جارٍ تحديث موعد الفجر…',
        ),
      );

      try {
        final isAndroid = Platform.isAndroid;
        var exactAlarmsGranted = true;
        if (isAndroid) {
          try {
            exactAlarmsGranted = await Permission.scheduleExactAlarm.isGranted;
          } on Object {
            exactAlarmsGranted = false;
          }
        }

        final ringing = _managedAlarmIsRinging();
        final gate = ScheduleGate.evaluate(
          settings: settings,
          occurrences: occurrences,
          exactAlarmsGranted: exactAlarmsGranted,
          isAndroid: isAndroid,
          isRinging: ringing,
        );

        switch (gate) {
          case ScheduleGateResult.ringing:
            const result = ScheduleStatus(
              ScheduleHealth.ringing,
              'المنبّه يرنّ حالياً؛ أكمل التحدي لإيقافه.',
            );
            _setStatus(result);
            return result;

          case ScheduleGateResult.permissionMissing:
            await _cancelManaged();
            await _notifications.cancelPreFajrReminder();
            await _notifications.cancelRenewalNudge();
            const result = ScheduleStatus(
              ScheduleHealth.permissionMissing,
              'صلاحية المنبّه الدقيق غير مفعّلة.',
            );
            _setStatus(result);
            await _logOnce(
              signature: 'exact_permission',
              kind: 'permission_missing',
              messageAr:
                  'لم يُجدوَل المنبّه لأن صلاحية المنبّه الدقيق غير مفعّلة.',
            );
            return result;

          case ScheduleGateResult.disabled:
            final hadAlarms = await _hasManagedAlarms();
            await _cancelManaged();
            await _notifications.cancelPreFajrReminder();
            await _notifications.cancelRenewalNudge();
            if (hadAlarms) {
              await _log(
                kind: 'alarm_disabled',
                messageAr: 'تم إيقاف منبّه الفجر من المفتاح الرئيسي.',
              );
            }
            const result = ScheduleStatus(
              ScheduleHealth.disabled,
              'منبّه الفجر متوقف.',
            );
            _setStatus(result);
            return result;

          case ScheduleGateResult.needsLocation:
            await _cancelManaged();
            await _notifications.cancelPreFajrReminder();
            await _notifications.cancelRenewalNudge();
            const result = ScheduleStatus(
              ScheduleHealth.needsLocation,
              'اختر موقعاً لحساب الفجر وجدولة المنبّه.',
            );
            _setStatus(result);
            return result;

          case ScheduleGateResult.schedule:
            break;
        }

        final now = DateTime.now();
        final existing = (await Alarm.getAlarms())
            .where((alarm) => isManagedId(alarm.id))
            .map(
              (alarm) => ScheduledAlarmSlot(
                id: alarm.id,
                scheduledFor: alarm.dateTime,
                signature: !restore && Alarm.scheduled.value.alarms.any((a) => a.id == alarm.id)
                    ? alarm.payload ?? '' : '',
              ),
            )
            .toList(growable: false);

        // Do not displace a slot that is about to ring or entering native playback.
        if (existing.any((slot) => slot.scheduledFor.difference(now).inSeconds.abs() <= 90)) {
          const result = ScheduleStatus(ScheduleHealth.ringing, 'اقترب الرنين؛ سيُجدّد الجدول بعده.');
          _setStatus(result);
          return result;
        }
        final ids = stableSlots(occurrences, existing);
        final plan = SchedulePlanner.build(
          occurrences: occurrences,
          existing: existing,
          windowSize: windowSize,
          idForSlot: (index) => ids[index],
          isManagedId: isManagedId,
          signatureFor: (occurrence, slot) =>
              _payload(occurrence, settings).encode(),
          now: now,
        );

        if (plan.daysScheduled == 0 || plan.occurrences.isEmpty) {
          await _cancelManaged();
          await _notifications.cancelPreFajrReminder();
          await _notifications.cancelRenewalNudge();
          const result = ScheduleStatus(
            ScheduleHealth.failed,
            'لم يتبقَّ موعد فجر صالح لليوم؛ سيُعاد الحساب تلقائياً.',
          );
          _setStatus(result);
          return result;
        }

        final failures = _ApplyFailures();
        for (final action in plan.actions) {
          if (_managedAlarmIsRinging()) {
            const result = ScheduleStatus(ScheduleHealth.ringing, 'المنبّه يرنّ حالياً.');
            _setStatus(result);
            return result;
          }
          switch (action.type) {
            case ScheduleActionType.keep:
              break;
            case ScheduleActionType.cancel:
              try {
                await Alarm.stop(action.id);
              } on Object {
                failures.count++;
              }
              break;
            case ScheduleActionType.schedule:
              final occurrence = action.occurrence;
              if (occurrence == null) break;
              try {
                await _armSlot(action.id, occurrence, settings);
              } on Object catch (error) {
                failures.count++;
                if (action.id == ids.first) failures.firstSlot = true;
                await _logOnce(
                  signature: 'slot_failed:${error.runtimeType}',
                  kind: 'schedule_failed',
                  messageAr: 'تعذّرت جدولة أحد أيام المنبّه. سيُعاد المحاولة تلقائياً.',
                  scheduledFor: occurrence.fajr,
                  reason: error.runtimeType.toString(),
                );
              }
              break;
          }
        }

        String? warning;
        if (failures.count > 0) {
          warning = failures.firstSlot
              ? 'تعذّرت جدولة أقرب موعد فجر. تحقّق من صلاحيات المنبّه.'
              : 'تعذّرت جدولة بعض الأيام القادمة؛ سيُعاد المحاولة تلقائياً.';
        }
        if (!failures.firstSlot && plan.daysScheduled < windowSize) {
          warning ??= 'تم تجهيز ${plan.daysScheduled} من $windowSize أيام فقط.';
        }

        final reminderWarning = await _syncReminder(settings, occurrences);
        warning ??= reminderWarning;

        await _syncRenewalNudge(occurrences, now);

        if (plan.changed && !failures.firstSlot) {
          final first = plan.occurrences.first;
          await _log(
            kind: 'alarm_scheduled',
            messageAr:
                'تم تجديد جدولة منبّه الفجر ${formatClockTime(first.fajr)} — ${_daysLabel(plan.daysScheduled)} مقدَّماً.',
            scheduledFor: first.fajr,
          );
        }

        final result = failures.firstSlot
            ? ScheduleStatus(
                ScheduleHealth.failed,
                'تعذّر تحديث المنبّه. حاول مرة أخرى.',
                warning: warning,
              )
            : ScheduleStatus(
                ScheduleHealth.scheduled,
                'المنبّه مجدوَل ${formatClockTime(plan.occurrences.first.fajr)} · ${_daysLabel(plan.daysScheduled)} مقدَّماً.',
                warning: warning,
              );
        _setStatus(result);
        if (!failures.firstSlot) _lastFailureSignature = null;
        return result;
      } on Object catch (error) {
        const result = ScheduleStatus(
          ScheduleHealth.failed,
          'تعذّر تحديث المنبّه. حاول مرة أخرى.',
        );
        _setStatus(result);
        await _logOnce(
          signature: 'schedule_failed:${error.runtimeType}',
          kind: 'schedule_failed',
          messageAr:
              'حدث خطأ أثناء جدولة المنبّه؛ راجع صلاحيات المنبّه الدقيق.',
          reason: error.runtimeType.toString(),
        );
        return result;
      }
    });
  }

  Future<void> _armSlot(
    int id,
    FajrOccurrence occurrence,
    AppSettings settings,
  ) async {
    final payload = _payload(occurrence, settings);
    final alarmSettings = AlarmSettings(
      id: id,
      dateTime: DateTime.fromMillisecondsSinceEpoch(occurrence.fajr.millisecondsSinceEpoch),
      assetAudioPath: null,
      loopAudio: true,
      vibrate: true,
      warningNotificationOnKill: Platform.isIOS,
      androidFullScreenIntent: true,
      androidStopAlarmOnTermination: false,
      androidAlarmClock: true,
      iOSBackgroundAudio: true,
      allowAlarmOverlap: false,
      // Alarm.set otherwise stops even unrelated IDs sharing this second.
      allowSameSecondScheduling: true,
      payload: payload.encode(),
      volumeSettings: VolumeSettings.fade(
        volume: 0.9,
        fadeDuration: const Duration(seconds: 8),
        volumeEnforced: true,
        showSystemUI: false,
      ),
      notificationSettings: const NotificationSettings(
        title: 'حان وقت الفجر',
        body: 'افتح التطبيق لإيقاف المنبّه بعد إتمام التحدي.',
        // No native stop/snooze action: both would bypass the challenge.
        stopButton: null,
        androidSnoozeButton: null,
        androidStopAlarmOnDismiss: false,
      ),
    );
    final success = await Alarm.set(alarmSettings: alarmSettings);
    if (!success) {
      throw StateError('Alarm.set returned false');
    }
  }

  Future<String?> _syncReminder(
    AppSettings settings,
    List<FajrOccurrence> occurrences,
  ) async {
    if (!settings.preFajrReminderEnabled) {
      await _notifications.cancelPreFajrReminder();
      return null;
    }

    final plan = ReminderPlan.forWindow(occurrences, DateTime.now());
    if (!plan.shouldSchedule) {
      await _notifications.cancelPreFajrReminder();
      return null;
    }

    try {
      await _notifications.schedulePreFajrReminder(
        reminderTime: plan.at!,
        cityLabel: plan.occurrence!.cityLabel,
        fajrTime: plan.occurrence!.fajr,
      );
      return null;
    } on Object {
      const warning = 'تعذّر جدولة التذكير؛ تحقّق من صلاحية الإشعارات.';
      await _logOnce(
        signature: 'reminder_failed',
        kind: 'reminder_failed',
        messageAr: warning,
        scheduledFor: plan.at,
      );
      return warning;
    }
  }

  Future<void> _syncRenewalNudge(
    List<FajrOccurrence> occurrences,
    DateTime now,
  ) async {
    final at = RenewalNudgePlan.forWindow(occurrences, now);
    if (at == null) {
      await _notifications.cancelRenewalNudge();
      return;
    }
    try {
      await _notifications.scheduleRenewalNudge(
        at: at,
        windowEnd: occurrences.last.fajr,
      );
    } on Object {
      // A missing nudge must never block scheduling the alarm itself.
    }
  }

  AlarmPayload _payload(FajrOccurrence occurrence, AppSettings settings) {
    return AlarmPayload(
      scheduledFor: occurrence.fajr.toUtc(),
      cityLabel: occurrence.cityLabel,
      method: settings.calculationMethod,
      challengeType: settings.challengeType,
      targetSteps: settings.safeTargetSteps,
      qrPayload: settings.normalizedQrPayload,
    );
  }

  bool _managedAlarmIsRinging() {
    try {
      return Alarm.ringing.value.alarms.any((alarm) => isManagedId(alarm.id));
    } on Object {
      return false;
    }
  }

  Future<bool> _hasManagedAlarms() async {
    try {
      final alarms = await Alarm.getAlarms();
      return alarms.any((alarm) => isManagedId(alarm.id));
    } on Object {
      return false;
    }
  }

  Future<void> _cancelManaged() async {
    final alarms = await Alarm.getAlarms();
    var failed = false;
    for (final alarm in alarms) {
      if (!isManagedId(alarm.id)) continue;
      if (_managedAlarmIsRinging()) return;
      try {
        if (!await Alarm.stop(alarm.id)) failed = true;
      } on Object {
        failed = true;
      }
    }
    if (failed) throw StateError('Alarm cancellation failed');
  }

  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  void _setStatus(ScheduleStatus value) => status.value = value;

  Future<void> _log({
    required String kind,
    required String messageAr,
    DateTime? scheduledFor,
    String? reason,
  }) async {
    final now = DateTime.now();
    await _logs.add(
      AlarmLog(
        id: '${now.microsecondsSinceEpoch}',
        createdAt: now,
        kind: kind,
        messageAr: messageAr,
        scheduledFor: scheduledFor,
        reason: reason,
      ),
    );
  }

  Future<void> _logOnce({
    required String signature,
    required String kind,
    required String messageAr,
    DateTime? scheduledFor,
    String? reason,
  }) async {
    if (_lastFailureSignature == signature) return;
    _lastFailureSignature = signature;
    await _log(
      kind: kind,
      messageAr: messageAr,
      scheduledFor: scheduledFor,
      reason: reason,
    );
  }

  static String _daysLabel(int days) {
    if (days == 1) return 'يوم واحد';
    if (days == 2) return 'يومان';
    return '$days أيام';
  }

  void dispose() => status.dispose();
}

class _ApplyFailures {
  int count = 0;
  bool firstSlot = false;
}
