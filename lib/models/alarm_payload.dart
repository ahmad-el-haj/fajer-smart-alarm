import 'dart:convert';

import 'package:alarm/alarm.dart';
import 'package:flutter/foundation.dart';

import 'app_settings.dart';

/// Immutable snapshot of the settings that were active when the alarm rang.
/// This prevents a settings change from weakening an already-ringing challenge.
@immutable
class AlarmPayload {
  const AlarmPayload({
    required this.scheduledFor,
    required this.cityLabel,
    required this.method,
    required this.challengeType,
    required this.targetSteps,
    this.qrPayload,
  });

  final DateTime scheduledFor;
  final String cityLabel;
  final CalculationMethodChoice method;
  final ChallengeType challengeType;
  final int targetSteps;
  final String? qrPayload;

  Map<String, dynamic> toJson() => {
    'version': 1,
    'scheduledFor': scheduledFor.toIso8601String(),
    'cityLabel': cityLabel,
    'method': method.storageKey,
    'challengeType': challengeType.storageKey,
    'targetSteps': targetSteps.clamp(10, 50),
    'qrPayload': qrPayload?.trim(),
  };

  String encode() => jsonEncode(toJson());

  static AlarmPayload? tryDecode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final scheduledFor = DateTime.tryParse(
        decoded['scheduledFor'] as String? ?? '',
      );
      if (scheduledFor == null) return null;
      return AlarmPayload(
        scheduledFor: scheduledFor,
        cityLabel: decoded['cityLabel'] as String? ?? 'موقعك',
        method: CalculationMethodChoice.fromStorage(
          decoded['method'] as String?,
        ),
        challengeType: ChallengeType.fromStorage(
          decoded['challengeType'] as String?,
        ),
        targetSteps: ((decoded['targetSteps'] as num?)?.round() ?? 20).clamp(
          10,
          50,
        ),
        qrPayload: (decoded['qrPayload'] as String?)?.trim(),
      );
    } on Object {
      return null;
    }
  }

  static AlarmPayload fromAlarm(AlarmSettings alarm, AppSettings fallback) {
    return tryDecode(alarm.payload) ??
        AlarmPayload(
          scheduledFor: alarm.dateTime,
          cityLabel: fallback.location?.cityLabel ?? 'موقعك',
          method: fallback.calculationMethod,
          challengeType: fallback.challengeType,
          targetSteps: fallback.safeTargetSteps,
          qrPayload: fallback.normalizedQrPayload,
        );
  }
}
