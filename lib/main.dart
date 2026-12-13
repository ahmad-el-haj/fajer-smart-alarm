import 'dart:async';

import 'package:alarm/alarm.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'data/alarm_log_repository.dart';
import 'data/settings_repository.dart';
import 'services/alarm_scheduler.dart';
import 'services/alarm_session.dart';
import 'services/location_service.dart';
import 'services/notification_service.dart';
import 'services/permission_service.dart';
import 'services/prayer_time_service.dart';
import 'state/app_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final preferences = await SharedPreferences.getInstance();
  final settingsRepository = SettingsRepository(preferences);
  final logRepository = AlarmLogRepository(preferences);
  final notificationService = NotificationService();
  await notificationService.initialize();

  // Manual acknowledgement lets AlarmSession durably log native reboot/drop
  // events before confirming them.
  await Alarm.init(acknowledgeEventsAutomatically: false);
  if (Alarm.iOS) {
    await Alarm.setWarningNotificationOnKill(
      'قد لا يعمل المنبّه بعد إغلاق التطبيق',
      'أعد فتح منبّه الفجر بعد إعادة تشغيل الجهاز للتأكد من جدولة الموعد.',
    );
  }

  final controller = AppController(
    settingsRepository: settingsRepository,
    logRepository: logRepository,
    locationService: LocationService(),
    prayerTimeService: const PrayerTimeService(),
    permissionService: PermissionService(),
    notificationService: notificationService,
    alarmScheduler: AlarmScheduler(
      logs: logRepository,
      notifications: notificationService,
    ),
  );

  // The session reports ringing changes; the controller uses that to slide the
  // seven-day window forward as soon as the challenge ends.
  final alarmSession = AlarmSession(
    logs: logRepository,
    onAlarmStateChanged: controller.onAlarmStateChanged,
  );
  await alarmSession.start();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AlarmSession>.value(value: alarmSession),
        ChangeNotifierProvider<AppController>.value(value: controller),
      ],
      child: const FajrAlarmApp(),
    ),
  );

  unawaited(controller.initialize());
}
