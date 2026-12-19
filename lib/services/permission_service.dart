import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/permission_snapshot.dart';
import 'location_service.dart';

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
          false;
    } on Object {
      return false;
    }
  }

  Future<PermissionSnapshot> checkAlarm(bool walking) async {
    final android = Platform.isAndroid;
    final activity = walking && await (android
        ? Permission.activityRecognition : Permission.sensors).isGranted;
    return PermissionSnapshot(
      notifications: await Permission.notification.isGranted,
      exactAlarms: !android || await Permission.scheduleExactAlarm.isGranted,
      fullScreenIntent: await _fullScreenIntentLikelyGranted(),
      activityRecognition: activity,
      stepCounter: activity && (!android ||
          await _platformChannel.invokeMethod<bool>('hasStepCounter') == true),
      camera: !walking && await Permission.camera.isGranted,
    );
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
        if (await Permission.notification.isGranted) return true;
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
        return Permission.scheduleExactAlarm.request().isGranted;
      case DiagnosticPermission.fullScreenIntent:
        if (!Platform.isAndroid) return true;
        final result = await _notifications
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestFullScreenIntentPermission();
        return result ?? await _fullScreenIntentLikelyGranted();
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
        try {
          await ensureGpsAccess(check: Geolocator.checkPermission,
              request: Geolocator.requestPermission,
              enabled: Geolocator.isLocationServiceEnabled);
          return true;
        } on LocationException catch (error) {
          if (error.kind == LocationFailureKind.servicesDisabled) {
            await Geolocator.openLocationSettings();
          } else if (error.kind == LocationFailureKind.permissionDeniedForever) {
            await openAppSettings();
          }
          return false;
        }
    }
  }

  Future<bool> openSettings() => openAppSettings();
}
