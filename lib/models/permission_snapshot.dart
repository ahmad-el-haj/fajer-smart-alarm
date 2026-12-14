import 'package:flutter/foundation.dart';

enum DiagnosticPermission {
  notifications,
  exactAlarms,
  fullScreenIntent,
  activityRecognition,
  camera,
  location,
}

@immutable
class PermissionSnapshot {
  const PermissionSnapshot({
    this.notifications = false,
    this.exactAlarms = false,
    this.fullScreenIntent = false,
    this.activityRecognition = false,
    this.stepCounter = false,
    this.camera = false,
    this.location = false,
  });

  final bool notifications;
  final bool exactAlarms;
  final bool fullScreenIntent;
  final bool activityRecognition;
  final bool stepCounter;
  final bool camera;

  bool readyForAlarm({required bool walking}) =>
      notifications && exactAlarms && fullScreenIntent &&
      (walking ? activityRecognition && stepCounter : camera);
  final bool location;

  bool valueFor(DiagnosticPermission permission) => switch (permission) {
    DiagnosticPermission.notifications => notifications,
    DiagnosticPermission.exactAlarms => exactAlarms,
    DiagnosticPermission.fullScreenIntent => fullScreenIntent,
    DiagnosticPermission.activityRecognition => activityRecognition,
    DiagnosticPermission.camera => camera,
    DiagnosticPermission.location => location,
  };

  int get grantedCount => DiagnosticPermission.values.where(valueFor).length;
}
