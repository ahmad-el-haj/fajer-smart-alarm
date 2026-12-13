import 'package:flutter/services.dart';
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

  static const renewalChannelId = 'fajr.renewal.v1';
  static const renewalNotificationId = 1003;

  static const _reminderChannelName = 'تذكير ما قبل الفجر';
  static const _reminderChannelDescription =
      'تذكير قبل أذان الفجر بعشر دقائق للاستعداد والسحور';
  static const _renewalChannelName = 'تجديد جدولة المنبّه';
  static const _renewalChannelDescription =
      'تنبيه عند اقتراب نهاية الأيام المجدولة لتجديدها';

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

    await _ensureChannels();
  }

  Future<void> refreshLocalTimezone() async {
    try {
      final identifier = (await FlutterTimezone.getLocalTimezone()).identifier;
      tz.setLocalLocation(tz.getLocation(identifier));
    } on Object {
      tz.setLocalLocation(tz.UTC);
    }
  }

  Future<void> _ensureChannels() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return;
    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        reminderChannelId,
        _reminderChannelName,
        description: _reminderChannelDescription,
        importance: Importance.max,
      ),
    );
    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        renewalChannelId,
        _renewalChannelName,
        description: _renewalChannelDescription,
        importance: Importance.defaultImportance,
      ),
    );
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
      _reminderChannelName,
      channelDescription: _reminderChannelDescription,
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

    Future<void> schedule(AndroidScheduleMode mode) {
      return _plugin.zonedSchedule(
        id: reminderNotificationId,
        title: 'بعد ١٠ دقائق: أذان الفجر',
        body:
            'حان وقت الاستعداد للسحور في $cityLabel. الفجر ${_time(fajrTime)}',
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: mode,
        payload: 'pre_fajr_reminder',
      );
    }

    try {
      await schedule(AndroidScheduleMode.exactAllowWhileIdle);
    } on PlatformException {
      // Without the exact-alarm permission Android rejects the exact request.
      // An inexact reminder may arrive a little late, which is still better
      // than dropping it silently.
      await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
    }
  }

  Future<void> cancelPreFajrReminder() async {
    await _plugin.cancel(id: reminderNotificationId);
  }

  /// Schedules the renewal nudge at [at].
  ///
  /// Inexact on purpose: it is a reminder to open the app, not an alarm, and it
  /// must still work when the exact-alarm permission was revoked.
  Future<void> scheduleRenewalNudge({
    required DateTime at,
    required DateTime windowEnd,
  }) async {
    await cancelRenewalNudge();
    if (!at.isAfter(DateTime.now())) return;

    const androidDetails = AndroidNotificationDetails(
      renewalChannelId,
      _renewalChannelName,
      channelDescription: _renewalChannelDescription,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      category: AndroidNotificationCategory.reminder,
    );
    const darwinDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentSound: false,
      presentBadge: false,
    );
    const details = NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
      macOS: null,
    );

    await _plugin.zonedSchedule(
      id: renewalNotificationId,
      title: 'جدّد جدولة منبّه الفجر',
      body:
          'اقتربت نهاية الأيام المجدولة (${_date(windowEnd)}). اضغط لفتح التطبيق وتجديدها.',
      scheduledDate: tz.TZDateTime.from(at, tz.local),
      notificationDetails: details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: 'renewal_nudge',
    );
  }

  Future<void> cancelRenewalNudge() async {
    await _plugin.cancel(id: renewalNotificationId);
  }

  static String _time(DateTime value) {
    final hour = value.hour.toString().padLeft(2, '0');
    final minute = value.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  static String _date(DateTime value) {
    final day = value.day.toString().padLeft(2, '0');
    final month = value.month.toString().padLeft(2, '0');
    return '$day/$month';
  }
}
