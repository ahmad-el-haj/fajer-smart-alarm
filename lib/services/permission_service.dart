import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/permission_snapshot.dart';

class PermissionService {
  PermissionService({FlutterLocalNotificationsPlugin? notifications})
    : _notifications = notifications ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _notifications;

  static const _platformChannel = MethodChannel('fajr_smart_alarm/platform');

  Future<PermissionSnapshot> checkAll() async {
    if (Platform.isAndroid) {
      final statuses = await Future.wait<bool>([
        Permission.notification.status.then((status) => status.isGranted),
        Permission.scheduleExactAlarm.status.then((status) => status.isGranted),
        _fullScreenIntentLikelyGranted(),
        Permission.activityRecognition.status.then(
          (status) => status.isGranted,
        ),
        Permission.camera.status.then((status) => status.isGranted),
        _locationGranted(),
      ]);
      return PermissionSnapshot(
        notifications: statuses[0],
        exactAlarms: statuses[1],
        fullScreenIntent: statuses[2],
        activityRecognition: statuses[3],
        camera: statuses[4],
        location: statuses[5],
      );
    }

    final statuses = await Future.wait<bool>([
      Permission.notification.status.then((status) => status.isGranted),
      _locationGranted(),
      Permission.sensors.status.then((status) => status.isGranted),
      Permission.camera.status.then((status) => status.isGranted),
    ]);
    return PermissionSnapshot(
      notifications: statuses[0],
      exactAlarms: true, // Not an iOS permission concept.
      fullScreenIntent: true, // Not an iOS permission concept.
      location: statuses[1],
      activityRecognition: statuses[2],
      camera: statuses[3],
    );
  }

  Future<bool> _fullScreenIntentLikelyGranted() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _platformChannel.invokeMethod<bool>(
            'canUseFullScreenIntent',
          ) ??
          true;
    } on PlatformException {
      // Older plugins/OS versions do not expose this capability. It remains a
      // separate one-tap action in diagnostics.
      return true;
    } on MissingPluginException {
      return true;
    }
  }

  Future<bool> _locationGranted() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return false;
      final status = await Geolocator.checkPermission();
      return status == LocationPermission.always ||
          status == LocationPermission.whileInUse;
    } on Object {
      return false;
    }
  }

  Future<bool> ensureActivityRecognition() async {
    final permission = Platform.isAndroid
        ? Permission.activityRecognition
        : Permission.sensors;
    if (await permission.isGranted) return true;
    return permission.request().isGranted;
  }

  Future<bool> request(DiagnosticPermission permission) async {
    switch (permission) {
      case DiagnosticPermission.notifications:
        if (Platform.isAndroid) {
          final result = await _notifications
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()
              ?.requestNotificationsPermission();
          return result ?? await Permission.notification.request().isGranted;
        }
        return Permission.notification.request().isGranted;
      case DiagnosticPermission.exactAlarms:
        if (!Platform.isAndroid) return true;
        if (await Permission.scheduleExactAlarm.isGranted) return true;
        final requested = await Permission.scheduleExactAlarm.request();
        if (requested.isGranted) return true;
        await openAppSettings();
        return Permission.scheduleExactAlarm.isGranted;
      case DiagnosticPermission.fullScreenIntent:
        if (!Platform.isAndroid) return true;
        final result = await _notifications
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestFullScreenIntentPermission();
        return result ?? true;
      case DiagnosticPermission.activityRecognition:
        return ensureActivityRecognition();
      case DiagnosticPermission.camera:
        if (await Permission.camera.isGranted) return true;
        final status = await Permission.camera.request();
        if (status.isPermanentlyDenied || status.isRestricted) {
          await openAppSettings();
        }
        return status.isGranted;
      case DiagnosticPermission.location:
        if (!await Geolocator.isLocationServiceEnabled()) {
          await Geolocator.openLocationSettings();
        }
        var status = await Geolocator.checkPermission();
        if (status == LocationPermission.denied) {
          status = await Geolocator.requestPermission();
        }
        if (status == LocationPermission.deniedForever) {
          await openAppSettings();
        }
        return status == LocationPermission.always ||
            status == LocationPermission.whileInUse;
    }
  }

  Future<bool> openSettings() => openAppSettings();
}
