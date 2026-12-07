// ignore_for_file: prefer_initializing_formals
import 'dart:async';

import 'package:alarm/alarm.dart';
import 'package:alarm/utils/alarm_set.dart';
import 'package:flutter/foundation.dart';

import '../data/alarm_log_repository.dart';
import '../models/alarm_log.dart';
import 'alarm_scheduler.dart';

class AlarmSession extends ChangeNotifier {
  AlarmSession({required AlarmLogRepository logs}) : _logs = logs;

  final AlarmLogRepository _logs;

  StreamSubscription<AlarmSet>? _ringingSubscription;
  StreamSubscription<AlarmEvent>? _eventSubscription;
  AlarmSettings? _activeAlarm;
  int? _expectedStopId;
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
      if (alarm.id == AlarmScheduler.mainAlarmId) {
        next = alarm;
        break;
      }
    }

    final previousId = _activeAlarm?.id;
    final nextId = next?.id;
    _activeAlarm = next;

    if (previousId != nextId) {
      if (next != null) {
        unawaited(
          _log(
            id: 'ring-${next.id}-${DateTime.now().microsecondsSinceEpoch}',
            kind: initial ? 'alarm_resumed' : 'alarm_rang',
            messageAr: initial
                ? 'تم فتح التطبيق والمنبّه يرنّ؛ انتقل مباشرة إلى التحدي.'
                : 'رنّ منبّه الفجر وبدأ تحدّي الاستيقاظ.',
            scheduledFor: next.dateTime,
          ),
        );
      } else if (previousId != null) {
        if (_expectedStopId == previousId) {
          _expectedStopId = null;
        } else {
          unawaited(
            _log(
              id: 'stop-$previousId-${DateTime.now().microsecondsSinceEpoch}',
              kind: 'alarm_stopped',
              messageAr: 'توقّف المنبّه.',
            ),
          );
        }
      }
    }
    notifyListeners();
  }

  Future<void> _handleEvent(AlarmEvent event) async {
    try {
      if (event.id == AlarmScheduler.mainAlarmId) {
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
                'أعاد النظام جدولة المنبّه إلى ${_time(event.nextRingAt)}.',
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
    if (alarm == null) return false;
    _expectedStopId = alarm.id;
    final now = DateTime.now();
    await _logs.add(
      AlarmLog(
        id: 'finish-${alarm.id}-${now.microsecondsSinceEpoch}',
        createdAt: now,
        kind: kind,
        messageAr: messageAr,
        scheduledFor: alarm.dateTime,
        reason: reason,
      ),
    );
    return Alarm.stop(alarm.id);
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

  static String _time(DateTime value) =>
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

  @override
  void dispose() {
    _ringingSubscription?.cancel();
    _eventSubscription?.cancel();
    super.dispose();
  }
}
