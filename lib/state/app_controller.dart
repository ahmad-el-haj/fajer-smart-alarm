// ignore_for_file: prefer_initializing_formals
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../data/alarm_log_repository.dart';
import '../data/settings_repository.dart';
import '../models/alarm_log.dart';
import '../models/app_location.dart';
import '../models/app_settings.dart';
import '../models/fajr_occurrence.dart';
import '../models/permission_snapshot.dart';
import '../services/alarm_scheduler.dart';
import '../services/fajr_window.dart';
import '../services/location_service.dart';
import '../services/notification_service.dart';
import '../services/permission_service.dart';
import '../services/prayer_time_service.dart';

class AppController extends ChangeNotifier with WidgetsBindingObserver {
  AppController({
    required SettingsRepository settingsRepository,
    required AlarmLogRepository logRepository,
    required LocationService locationService,
    required PrayerTimeService prayerTimeService,
    required PermissionService permissionService,
    required NotificationService notificationService,
    required AlarmScheduler alarmScheduler,
  }) : _settingsRepository = settingsRepository,
       _logRepository = logRepository,
       _locationService = locationService,
       _prayerTimeService = prayerTimeService,
       _permissionService = permissionService,
       _notificationService = notificationService,
       _alarmScheduler = alarmScheduler;

  final SettingsRepository _settingsRepository;
  final AlarmLogRepository _logRepository;
  final LocationService _locationService;
  final PrayerTimeService _prayerTimeService;
  final PermissionService _permissionService;
  final NotificationService _notificationService;
  final AlarmScheduler _alarmScheduler;

  AppSettings _settings = const AppSettings();
  FajrOccurrence? _nextFajr;
  PermissionSnapshot _permissions = const PermissionSnapshot();
  List<AlarmLog> _logs = const [];
  ScheduleStatus _scheduleStatus = const ScheduleStatus(
    ScheduleHealth.idle,
    '',
  );
  bool _isBootstrapping = true;
  bool _isLocating = false;
  bool _isResyncing = false;
  String? _locationError;
  bool _initialized = false;
  bool _disposed = false;

  Timer? _midnightTimer;
  Timer? _clockWatchTimer;
  Future<void> _settingsWriteQueue = Future<void>.value();
  Future<void> _resyncQueue = Future<void>.value();
  String _lastClockKey = '';

  AppSettings get settings => _settings;
  FajrOccurrence? get nextFajr => _nextFajr;
  PermissionSnapshot get permissions => _permissions;
  List<AlarmLog> get logs => List.unmodifiable(_logs);
  ScheduleStatus get scheduleStatus => _scheduleStatus;
  bool get isBootstrapping => _isBootstrapping;
  bool get isLocating => _isLocating;
  bool get isResyncing => _isResyncing;
  String? get locationError => _locationError;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    WidgetsBinding.instance.addObserver(this);
    _alarmScheduler.status.addListener(_onScheduleStatusChanged);

    try {
      _settings = _settingsRepository.load();
      _logs = _logRepository.load();
      notifyListeners();
      await refreshPermissions();
      await resync();
    } on Object {
      _locationError =
          'تعذّر تحميل الإعدادات المحلية. يمكنك متابعة الإعداد يدوياً.';
    } finally {
      _isBootstrapping = false;
      notifyListeners();
      _startClockMonitoring();
    }
  }

  /// Called by [AlarmSession] when an alarm starts or stops ringing.
  ///
  /// Ringing itself is handled by the scheduler gate; the call after the alarm
  /// stops is what slides the seven-day window forward, so the next Fajr is
  /// armed without the user having to reopen the app.
  void onAlarmStateChanged() {
    if (!_initialized || _disposed) return;
    unawaited(resync());
  }

  LocationFailureKind? locationFailure;
  int _locationAttempt = 0;

  Future<bool> detectLocation(Future<AppLocation?> Function(AppLocation) confirm) async {
    if (_isLocating) return false;
    final attempt = ++_locationAttempt;
    locationFailure = null;
    _isLocating = true;
    _locationError = null;
    notifyListeners();
    try {
      final location = await _locationService.acquireCurrentLocation();
      if (_disposed || attempt != _locationAttempt) return false;
      final accepted = await confirm(location);
      if (accepted == null || _disposed || attempt != _locationAttempt) return false;
      await selectLocation(accepted);
      return _locationError == null;
    } on LocationException catch (error) {
      if (attempt != _locationAttempt) return false;
      locationFailure = error.kind;
      _locationError = error.messageAr;
      return false;
    } on Object {
      if (attempt != _locationAttempt) return false;
      _locationError = 'حدث خطأ غير متوقع أثناء تحديد الموقع.';
      return false;
    } finally {
      _isLocating = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> selectLocation(AppLocation location) async {
    if (location.source != LocationSource.gps) _locationAttempt++;
    locationFailure = null;
    if (!location.isValid) {
      _locationError = 'الإحداثيات أو اسم المدينة غير صالح.';
      notifyListeners();
      return;
    }
    _locationError = null;
    await _applySettings(
      _settings.copyWith(location: location.copyWith(
        confirmedAt: DateTime.now().toUtc().toIso8601String(),
      )),
    );
  }

  Future<void> adjustFajr(int minutes) =>
      _applySettings(_settings.copyWith(adjustment: minutes));

  Future<void> setAlarmEnabled(bool enabled) async {
    await _applySettings(_settings.copyWith(alarmEnabled: enabled));
  }

  Future<void> setPreFajrReminderEnabled(bool enabled) async {
    await _applySettings(_settings.copyWith(preFajrReminderEnabled: enabled));
  }

  Future<void> setChallengeType(ChallengeType type) async {
    await _applySettings(_settings.copyWith(challengeType: type));
  }

  Future<void> setTargetSteps(int steps) async {
    await _applySettings(_settings.copyWith(targetSteps: steps.clamp(10, 50)));
  }

  Future<void> saveQrPayload(String payload) async {
    final normalized = payload.trim();
    await _applySettings(
      _settings.copyWith(
        qrPayload: normalized,
        clearQrPayload: normalized.isEmpty,
      ),
    );
  }

  Future<void> setCalculationMethod(CalculationMethodChoice method) async {
    await _applySettings(
      _settings.copyWith(
        calculationMethod: method,
        calculationMethodManuallySelected: true,
      ),
    );
  }

  Future<void> setMadhab(MadhabChoice madhab) async {
    await _applySettings(_settings.copyWith(madhab: madhab));
  }

  Future<PermissionSnapshot> alarmReadiness(bool walking) =>
      _permissionService.checkAlarm(walking);

  Future<void> refreshPermissions() async {
    try {
      _permissions = await _permissionService.checkAll();
    } on Object {
      _permissions = const PermissionSnapshot();
    }
    notifyListeners();
  }

  Future<bool> requestPermission(DiagnosticPermission permission) async {
    try {
      final granted = await _permissionService.request(permission);
      await refreshPermissions();
      return granted;
    } on Object {
      await refreshPermissions();
      return false;
    }
  }

  Future<void> openAppSettings() async {
    await _permissionService.openSettings();
  }

  Future<void> reloadLogs() async {
    _logs = _logRepository.load();
    notifyListeners();
  }

  Future<void> clearLogs() async {
    await _logRepository.clear();
    _logs = const [];
    notifyListeners();
  }

  Future<void> resync({bool restore = false}) {
    final operation = _resyncQueue.then((_) async {
      _isResyncing = true;
      notifyListeners();
      try {
        var renewalFailed = false;
        if (Platform.isAndroid) {
          try {
            await const MethodChannel('fajr_smart_alarm/renewal')
                .invokeMethod<void>('enabled', _settings.alarmEnabled);
          } on Object {
            renewalFailed = true;
          }
        }
        await _notificationService.refreshLocalTimezone();
        final occurrences = FajrWindow(service: _prayerTimeService)
            .upcoming(_settings, DateTime.now());
        _nextFajr = occurrences.isEmpty ? null : occurrences.first;
        notifyListeners();
        _scheduleStatus = await _alarmScheduler.reconcile(
          settings: _settings,
          occurrences: occurrences,
          restore: restore,
        );
        if (_scheduleStatus.health == ScheduleHealth.scheduled &&
            _scheduleStatus.warning == null && occurrences.isNotEmpty) {
          try {
            await _settingsRepository.recordWindow(occurrences.last.fajr);
          } on Object {
            // Diagnostic metadata is not the source of truth for armed slots.
          }
        }
        if (renewalFailed && _settings.alarmEnabled) {
          _scheduleStatus = ScheduleStatus(_scheduleStatus.health,
              _scheduleStatus.message, warning: 'تعذّر تشغيل التجديد التلقائي. أعد المحاولة.');
        }
      } on PrayerTimeException catch (error) {
        _nextFajr = null;
        // Invalid settings must not leave yesterday's alarms armed. An empty
        // window makes the scheduler cancel the managed slots.
        try {
          await _alarmScheduler.reconcile(
            settings: _settings,
            occurrences: const [],
          );
        } on Object {
          // The Arabic failure below is the message the user needs.
        }
        _scheduleStatus = ScheduleStatus(
          ScheduleHealth.failed,
          error.messageAr,
        );
      } on Object {
        _scheduleStatus = const ScheduleStatus(
          ScheduleHealth.failed,
          'تعذّر تحديث موعد الفجر. حاول مرة أخرى.',
        );
      } finally {
        _logs = _logRepository.load();
        _isResyncing = false;
        notifyListeners();
      }
    });
    _resyncQueue = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }

  Future<void> _applySettings(AppSettings next, {bool reconcile = true}) async {
    _settings = next;
    notifyListeners();
    final operation = _settingsWriteQueue.then((_) async {
      await _settingsRepository.save(next);
    });
    _settingsWriteQueue = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    try {
      await operation;
      if (reconcile && identical(_settings, next)) await resync();
    } on Object {
      if (identical(_settings, next)) {
        final saved = _settingsRepository.load();
        if (saved.location?.confirmedAt != next.location?.confirmedAt) {
          _locationError = 'تعذّر حفظ الموقع. حاول مجدداً.';
        }
        _settings = saved;
        await resync();
      }
      _scheduleStatus = const ScheduleStatus(
        ScheduleHealth.failed,
        'تعذّر حفظ الإعدادات على الجهاز.',
      );
      notifyListeners();
    }
  }

  void _onScheduleStatusChanged() {
    _scheduleStatus = _alarmScheduler.status.value;
    notifyListeners();
  }

  void _startClockMonitoring() {
    _lastClockKey = _clockKey(DateTime.now());
    _armMidnightTimer();
    _clockWatchTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      final now = DateTime.now();
      if (_clockKey(now) != _lastClockKey) {
        _lastClockKey = _clockKey(now);
        unawaited(resync());
        _armMidnightTimer();
      }
    });
  }

  void _armMidnightTimer() {
    _midnightTimer?.cancel();
    final now = DateTime.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    final delay =
        nextMidnight.difference(now) + const Duration(milliseconds: 500);
    _midnightTimer = Timer(delay < Duration.zero ? Duration.zero : delay, () {
      unawaited(resync());
      _armMidnightTimer();
    });
  }

  static String _clockKey(DateTime now) =>
      '${now.year}-${now.month}-${now.day}|${now.timeZoneOffset.inMinutes}';

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(refreshPermissions());
      unawaited(resync());
      _armMidnightTimer();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _midnightTimer?.cancel();
    _clockWatchTimer?.cancel();
    _alarmScheduler.status.removeListener(_onScheduleStatusChanged);
    _alarmScheduler.dispose();
    super.dispose();
  }
}

extension AppControllerProvider on BuildContext {
  AppController get appController => watch<AppController>();
}
