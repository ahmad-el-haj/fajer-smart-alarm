// ignore_for_file: prefer_initializing_formals
import 'dart:convert';
import 'dart:io';

import 'package:alarm/alarm.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

import '../data/alarm_log_repository.dart';
import '../models/alarm_log.dart';
import '../models/alarm_payload.dart';
import '../models/app_settings.dart';
import '../models/fajr_occurrence.dart';
import 'notification_service.dart';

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

  static const mainAlarmId = 1001;

  final ValueNotifier<ScheduleStatus> status = ValueNotifier<ScheduleStatus>(
    const ScheduleStatus(ScheduleHealth.idle, ''),
  );

  Future<void> _queue = Future<void>.value();
  String? _lastMainSignature;
  String? _lastFailureSignature;

  Future<ScheduleStatus> reconcile({
    required AppSettings settings,
    required FajrOccurrence? occurrence,
  }) {
    return _serialized(() async {
      _setStatus(
        const ScheduleStatus(
          ScheduleHealth.scheduling,
          'جارٍ تحديث موعد الفجر…',
        ),
      );

      try {
        if (await Alarm.isRinging(mainAlarmId)) {
          _setStatus(
            const ScheduleStatus(
              ScheduleHealth.ringing,
              'المنبّه يرنّ حالياً؛ أكمل التحدي لإيقافه.',
            ),
          );
          return status.value;
        }

        final exactAlarmsGranted = Platform.isAndroid
            ? await Permission.scheduleExactAlarm.isGranted
            : true;
        if (Platform.isAndroid && !exactAlarmsGranted) {
          await _cancelScheduledMain();
          await _notifications.cancelPreFajrReminder();
          _lastMainSignature = null;
          final result = const ScheduleStatus(
            ScheduleHealth.permissionMissing,
            'صلاحية المنبّه الدقيق غير مفعّلة.',
          );
          _setStatus(result);
          await _logOnce(
            signature: 'exact_permission',
            kind: 'permission_missing',
            messageAr:
                'لم يُجدّل المنبّه لأن صلاحية المنبّه الدقيق غير مفعّلة.',
          );
          return result;
        }

        if (!settings.alarmEnabled) {
          await _cancelScheduledMain();
          await _notifications.cancelPreFajrReminder();
          if (_lastMainSignature != null) {
            await _log(
              kind: 'alarm_disabled',
              messageAr: 'تم إيقاف منبّه الفجر من المفتاح الرئيسي.',
            );
          }
          _lastMainSignature = null;
          const result = ScheduleStatus(
            ScheduleHealth.disabled,
            'منبّه الفجر متوقف.',
          );
          _setStatus(result);
          return result;
        }

        if (occurrence == null || settings.location == null) {
          await _cancelScheduledMain();
          await _notifications.cancelPreFajrReminder();
          const result = ScheduleStatus(
            ScheduleHealth.needsLocation,
            'اختر موقعاً لحساب الفجر وجدولة المنبّه.',
          );
          _setStatus(result);
          return result;
        }

        if (!occurrence.fajr.isAfter(
          DateTime.now().add(const Duration(seconds: 1)),
        )) {
          const result = ScheduleStatus(
            ScheduleHealth.failed,
            'موعد الفجر المحسوب قديم؛ سيُعاد الحساب.',
          );
          _setStatus(result);
          return result;
        }

        final payload = AlarmPayload(
          scheduledFor: occurrence.fajr,
          cityLabel: occurrence.cityLabel,
          method: settings.calculationMethod,
          challengeType: settings.challengeType,
          targetSteps: settings.safeTargetSteps,
          qrPayload: settings.normalizedQrPayload,
        );
        final signature = _signature(payload);
        final existing = await Alarm.getAlarm(mainAlarmId);
        final sameSchedule =
            existing != null &&
            existing.dateTime.millisecondsSinceEpoch ==
                occurrence.fajr.millisecondsSinceEpoch &&
            existing.payload == payload.encode();

        if (!sameSchedule) {
          if (existing != null) await Alarm.stop(mainAlarmId);
          final alarmSettings = AlarmSettings(
            id: mainAlarmId,
            dateTime: occurrence.fajr,
            assetAudioPath: null,
            loopAudio: true,
            vibrate: true,
            warningNotificationOnKill: Platform.isIOS,
            androidFullScreenIntent: true,
            androidStopAlarmOnTermination: false,
            androidAlarmClock: true,
            iOSBackgroundAudio: true,
            allowAlarmOverlap: false,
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
          _lastMainSignature = signature;
          await _log(
            kind: 'alarm_scheduled',
            messageAr:
                'تم جدولة منبّه الفجر ${_time(occurrence.fajr)} في ${occurrence.cityLabel}.',
            scheduledFor: occurrence.fajr,
          );
        } else {
          _lastMainSignature = signature;
        }

        String? reminderWarning;
        if (settings.preFajrReminderEnabled) {
          try {
            await _notifications.schedulePreFajrReminder(
              reminderTime: occurrence.reminderTime,
              cityLabel: occurrence.cityLabel,
              fajrTime: occurrence.fajr,
            );
          } on Object {
            reminderWarning = 'تعذّر جدولة التذكير؛ تحقّق من صلاحية الإشعارات.';
            await _logOnce(
              signature: 'reminder_failed',
              kind: 'reminder_failed',
              messageAr: reminderWarning,
              scheduledFor: occurrence.reminderTime,
            );
          }
        } else {
          await _notifications.cancelPreFajrReminder();
        }

        final result = ScheduleStatus(
          ScheduleHealth.scheduled,
          'المنبّه مجدّل ${_time(occurrence.fajr)}.',
          warning: reminderWarning,
        );
        _setStatus(result);
        return result;
      } on Object catch (error) {
        final result = ScheduleStatus(
          ScheduleHealth.failed,
          'تعذّر تحديث المنبّه. حاول مرة أخرى.',
          warning: error.toString(),
        );
        _setStatus(result);
        await _logOnce(
          signature: 'schedule_failed:${error.runtimeType}',
          kind: 'schedule_failed',
          messageAr:
              'حدث خطأ أثناء جدولة المنبّه؛ راجع صلاحيات المنبّه الدقيق.',
          scheduledFor: occurrence?.fajr,
        );
        return result;
      }
    });
  }

  Future<void> _cancelScheduledMain() async {
    final existing = await Alarm.getAlarm(mainAlarmId);
    if (existing != null) await Alarm.stop(mainAlarmId);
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
  }) async {
    if (_lastFailureSignature == signature) return;
    _lastFailureSignature = signature;
    await _log(kind: kind, messageAr: messageAr, scheduledFor: scheduledFor);
  }

  static String _signature(AlarmPayload payload) =>
      jsonEncode(payload.toJson());

  static String _time(DateTime value) =>
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

  void dispose() => status.dispose();
}
