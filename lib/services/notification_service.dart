import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  NotificationService({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  static const reminderChannelId = 'fajr.reminders.v1';
  static const reminderNotificationId = 1002;

  Future<void> initialize() async {
    tz.initializeTimeZones();
    await refreshLocalTimezone();

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
        macOS: null,
      ),
    );

    const androidChannel = AndroidNotificationChannel(
      reminderChannelId,
      'تذكير ما قبل الفجر',
      description: 'تذكير قبل أذان الفجر بعشر دقائق للاستعداد والسحور',
      importance: Importance.max,
    );
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(androidChannel);
  }

  Future<void> refreshLocalTimezone() async {
    try {
      final identifier = (await FlutterTimezone.getLocalTimezone()).identifier;
      tz.setLocalLocation(tz.getLocation(identifier));
    } on Object {
      tz.setLocalLocation(tz.UTC);
    }
  }

  Future<void> schedulePreFajrReminder({
    required DateTime reminderTime,
    required String cityLabel,
    required DateTime fajrTime,
  }) async {
    await cancelPreFajrReminder();
    if (!reminderTime.isAfter(DateTime.now())) return;

    final scheduled = tz.TZDateTime.from(reminderTime, tz.local);
    const androidDetails = AndroidNotificationDetails(
      reminderChannelId,
      'تذكير ما قبل الفجر',
      channelDescription: 'تذكير قبل أذان الفجر بعشر دقائق للاستعداد والسحور',
      importance: Importance.max,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
      playSound: true,
      enableVibration: true,
    );
    const darwinDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentSound: true,
      presentBadge: false,
    );
    const details = NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
      macOS: null,
    );

    await _plugin.zonedSchedule(
      id: reminderNotificationId,
      title: 'بعد ١٠ دقائق: أذان الفجر',
      body: 'حان وقت الاستعداد للسحور في $cityLabel. الفجر ${_time(fajrTime)}',
      scheduledDate: scheduled,
      notificationDetails: details,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      payload: 'pre_fajr_reminder',
    );
  }

  Future<void> cancelPreFajrReminder() async {
    await _plugin.cancel(id: reminderNotificationId);
  }

  static String _time(DateTime value) {
    final hour = value.hour.toString().padLeft(2, '0');
    final minute = value.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }
}
