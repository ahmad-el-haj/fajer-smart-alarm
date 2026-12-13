import 'package:flutter/foundation.dart';

import 'fajr_occurrence.dart';

/// Snapshot of an alarm that is already armed on the device.
///
/// [signature] is the encoded alarm payload, which carries the Fajr time, the
/// city, and the challenge configuration captured when the alarm was scheduled.
@immutable
class ScheduledAlarmSlot {
  const ScheduledAlarmSlot({
    required this.id,
    required this.scheduledFor,
    required this.signature,
  });

  final int id;
  final DateTime scheduledFor;
  final String signature;
}

enum ScheduleActionType { keep, schedule, cancel }

@immutable
class ScheduleAction {
  const ScheduleAction.keep(this.id)
    : type = ScheduleActionType.keep,
      occurrence = null;

  const ScheduleAction.schedule(this.id, FajrOccurrence this.occurrence)
    : type = ScheduleActionType.schedule;

  const ScheduleAction.cancel(this.id)
    : type = ScheduleActionType.cancel,
      occurrence = null;

  final ScheduleActionType type;
  final int id;
  final FajrOccurrence? occurrence;

  bool get changesAlarm => type != ScheduleActionType.keep;
}

/// The difference between the desired rolling window of Fajr alarms and the
/// alarms currently armed on the device.
@immutable
class SchedulePlan {
  const SchedulePlan({
    required this.occurrences,
    required this.actions,
    required this.daysScheduled,
  });

  /// Future occurrences that fit inside the window, in chronological order.
  final List<FajrOccurrence> occurrences;

  final List<ScheduleAction> actions;

  /// Number of days the window actually covers.
  final int daysScheduled;

  bool get changed => actions.any((action) => action.changesAlarm);

  List<ScheduleAction> get schedules => actions
      .where((action) => action.type == ScheduleActionType.schedule)
      .toList(growable: false);

  List<ScheduleAction> get cancellations => actions
      .where((action) => action.type == ScheduleActionType.cancel)
      .toList(growable: false);
}

/// Pure planner that decides which alarm slots to keep, re-arm, or cancel.
///
/// Keeping the decision logic free of platform calls makes duplicate
/// prevention and rolling renewal testable without an Android device.
class SchedulePlanner {
  const SchedulePlanner._();

  /// Builds a plan for [occurrences] (already chronological).
  ///
  /// Slot `i` is always armed with [idForSlot]`(i)`, so an existing slot whose
  /// time or payload no longer matches is re-armed instead of duplicated.
  /// Managed slots that fall outside the new window are cancelled, and
  /// occurrences that are already in the past are never scheduled.
  static SchedulePlan build({
    required List<FajrOccurrence> occurrences,
    required List<ScheduledAlarmSlot> existing,
    required int windowSize,
    required int Function(int slot) idForSlot,
    required bool Function(int id) isManagedId,
    required String Function(FajrOccurrence occurrence, int slot) signatureFor,
    required DateTime now,
  }) {
    assert(windowSize > 0);

    final desired = <int, ({FajrOccurrence occurrence, String signature})>{};
    for (var slot = 0; slot < occurrences.length && slot < windowSize; slot++) {
      final occurrence = occurrences[slot];
      if (!occurrence.fajr.isAfter(now)) continue;
      final id = idForSlot(slot);
      desired[id] = (
        occurrence: occurrence,
        signature: signatureFor(occurrence, slot),
      );
    }

    final existingById = <int, ScheduledAlarmSlot>{
      for (final slot in existing) slot.id: slot,
    };

    final actions = <ScheduleAction>[];
    for (final entry in desired.entries) {
      final current = existingById[entry.key];
      final wanted = entry.value;
      final matches =
          current != null &&
          current.scheduledFor.millisecondsSinceEpoch ==
              wanted.occurrence.fajr.millisecondsSinceEpoch &&
          current.signature == wanted.signature;
      actions.add(
        matches
            ? ScheduleAction.keep(entry.key)
            : ScheduleAction.schedule(entry.key, wanted.occurrence),
      );
    }

    for (final slot in existing) {
      if (!isManagedId(slot.id)) continue;
      if (!desired.containsKey(slot.id)) {
        actions.add(ScheduleAction.cancel(slot.id));
      }
    }

    return SchedulePlan(
      occurrences: List<FajrOccurrence>.unmodifiable(
        desired.values.map((entry) => entry.occurrence),
      ),
      actions: List<ScheduleAction>.unmodifiable(actions),
      daysScheduled: desired.length,
    );
  }
}
