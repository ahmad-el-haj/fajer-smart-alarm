// ignore_for_file: prefer_initializing_formals
import 'dart:async';

import 'package:alarm/alarm.dart';
import 'package:alarm/utils/alarm_set.dart';
import 'package:flutter/foundation.dart';

import '../data/alarm_log_repository.dart';
import '../models/alarm_log.dart';
import '../utils/formatting.dart';
import 'alarm_scheduler.dart';

class AlarmSession extends ChangeNotifier {
  AlarmSession({required AlarmLogRepository logs, this.onAlarmStateChanged})
    : _logs = logs, _stop = Alarm.stop;

  @visibleForTesting
  AlarmSession.forTest(this._logs, this._activeAlarm, this._stop)
      : onAlarmStateChanged = null;

  final Future<bool> Function(int) _stop;

  final AlarmLogRepository _logs;

  /// Called when a managed alarm starts or stops ringing, so the controller can
  /// replenish the rolling window as soon as the challenge ends.
  final void Function()? onAlarmStateChanged;

  StreamSubscription<AlarmSet>? _ringingSubscription;
  StreamSubscription<AlarmEvent>? _eventSubscription;
  AlarmSettings? _activeAlarm;
  int? _expectedStopId;
  bool _stopping = false;
  bool _started = false;

  AlarmSettings? get activeAlarm => _activeAlarm;
  int? get activeAlarmId => _activeAlarm?.id;
  bool get isRinging => _activeAlarm != null;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    _applyRingingSet(Alarm.ringing.value, initial: true);
    _ringingSubscription = Alarm.ringing.listen(_applyRingingSet);
    _eventSubscription = Alarm.events.listen(_handleEvent);
  }

  void _applyRingingSet(AlarmSet set, {bool initial = false}) {
    AlarmSettings? next;
    for (final alarm in set.alarms) {
      if (AlarmScheduler.isManagedId(alarm.id)) {
        next = alarm;
        break;
      }
    }

    final previous = _activeAlarm;
    final changed = previous?.id != next?.id;
    _activeAlarm = next;

    if (changed) {
      if (next != null) {
        _expectedStopId = null;
        unawaited(
          _log(
            // Identity is the alarm id plus its scheduled instant, so the same
            // ring observed again after a restart is stored only once.
            id: 'ring-${next.id}-${next.dateTime.millisecondsSinceEpoch}',
            kind: 'alarm_rang',
            messageAr: initial
                ? 'المنبّه يرنّ الآن؛ أكمل التحدّي لإيقافه.'
                : 'رنّ منبّه الفجر وبدأ تحدّي الاستيقاظ.',
            scheduledFor: next.dateTime,
          ),
        );
      } else if (previous != null) {
        if (_expectedStopId == previous.id) {
          _expectedStopId = null;
        } else {
          unawaited(
            _log(
              id: 'stop-${previous.id}-${previous.dateTime.millisecondsSinceEpoch}',
              kind: 'alarm_stopped',
              messageAr: 'توقّف المنبّه.',
              scheduledFor: previous.dateTime,
            ),
          );
        }
      }
      onAlarmStateChanged?.call();
    }
    notifyListeners();
  }

  Future<void> _handleEvent(AlarmEvent event) async {
    try {
      if (AlarmScheduler.isManagedId(event.id)) {
        final eventId =
            'alarm-event-${event.id}-${event.recordedAt.microsecondsSinceEpoch}';
        if (event is AlarmDropped) {
          await _log(
            id: eventId,
            kind: 'alarm_missed',
            messageAr: 'لم يرنّ المنبّه لأن الجهاز كان مطفأً بعد موعد الفجر أو رفض النظام تشغيله.',
            scheduledFor: event.scheduledFor,
            reason: event.cause.name,
          );
        } else if (event is AlarmMoved) {
          await _log(
            id: eventId,
            kind: 'alarm_moved',
            messageAr:
                'أعاد النظام جدولة المنبّه إلى ${formatClockTime(event.nextRingAt)}.',
            scheduledFor: event.nextRingAt,
            reason: event.cause.name,
          );
        }
      }
    } finally {
      // Events are delivered at least once. Acknowledge only after the local
      // log write has completed.
      await Alarm.acknowledgeEvent(event);
    }
  }

  Future<bool> stopActive({
    required String kind,
    required String messageAr,
    String? reason,
    String? details,
  }) async {
    final alarm = _activeAlarm;
    if (alarm == null || _stopping) return false;
    _stopping = true;
    final id = 'finish-${alarm.id}-${alarm.dateTime.millisecondsSinceEpoch}';
    try {
      if (kind == 'EXCUSED_DISMISSAL') {
        // Persist the confirmed intent before crossing the platform boundary.
        // A crash must not turn an unconfirmed stop into a recorded success.
        await _logs.add(AlarmLog(
          id: id,
          createdAt: DateTime.now(),
          kind: 'excuse_pending',
          messageAr: 'سُجّل طلب الإعفاء ولم يُؤكّد إيقاف المنبّه.',
          scheduledFor: alarm.dateTime,
          reason: reason,
        ));
        if (_activeAlarm?.id != alarm.id ||
            _activeAlarm?.dateTime != alarm.dateTime) {
          return false;
        }
      }
      _expectedStopId = alarm.id;
      final stopped = await _stop(alarm.id);
      if (!stopped) {
        _expectedStopId = null;
        return false;
      }
      // Log only after the platform confirmed the stop, so history never claims
      // an alarm was dismissed when it is still sounding.
      await _logs.add(
        AlarmLog(
          id: id,
          createdAt: DateTime.now(),
          kind: kind,
          messageAr: messageAr,
          scheduledFor: alarm.dateTime,
          reason: reason,
        ),
      );
      return true;
    } on Object {
      _expectedStopId = null;
      rethrow;
    } finally {
      _stopping = false;
    }
  }

  Future<void> _log({
    required String id,
    required String kind,
    required String messageAr,
    DateTime? scheduledFor,
    String? reason,
  }) async {
    await _logs.add(
      AlarmLog(
        id: id,
        createdAt: DateTime.now(),
        kind: kind,
        messageAr: messageAr,
        scheduledFor: scheduledFor,
        reason: reason,
      ),
    );
  }

  @override
  void dispose() {
    _ringingSubscription?.cancel();
    _eventSubscription?.cancel();
    super.dispose();
  }
}
