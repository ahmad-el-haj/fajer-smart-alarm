import 'package:flutter/foundation.dart';

@immutable
class AlarmLog {
  const AlarmLog({
    required this.id,
    required this.createdAt,
    required this.kind,
    required this.messageAr,
    this.scheduledFor,
    this.reason,
  });

  final String id;
  final DateTime createdAt;
  final String kind;
  final String messageAr;
  final DateTime? scheduledFor;
  final String? reason;

  Map<String, dynamic> toJson() => {
    'id': id,
    'createdAt': createdAt.toIso8601String(),
    'kind': kind,
    'messageAr': messageAr,
    'scheduledFor': scheduledFor?.toIso8601String(),
    'reason': reason,
  };

  static AlarmLog? fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String?;
    final createdAt = DateTime.tryParse(json['createdAt'] as String? ?? '');
    final kind = json['kind'] as String?;
    final message = json['messageAr'] as String?;
    if (id == null || createdAt == null || kind == null || message == null) {
      return null;
    }
    return AlarmLog(
      id: id,
      createdAt: createdAt,
      kind: kind,
      messageAr: message,
      scheduledFor: DateTime.tryParse(json['scheduledFor'] as String? ?? ''),
      reason: json['reason'] as String?,
    );
  }
}
