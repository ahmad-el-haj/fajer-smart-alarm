import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/alarm_log.dart';

class AlarmLogRepository {
  AlarmLogRepository(this._preferences);

  final SharedPreferences _preferences;

  static const logsKey = 'fajr.alarm_logs.v1';
  static const maxLogs = 200;

  Future<void> _writeQueue = Future<void>.value();

  static Future<AlarmLogRepository> create() async {
    return AlarmLogRepository(await SharedPreferences.getInstance());
  }

  List<AlarmLog> load() {
    final raw = _preferences.getString(logsKey);
    if (raw == null) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final logs = decoded
          .whereType<Map<String, dynamic>>()
          .map(AlarmLog.fromJson)
          .whereType<AlarmLog>()
          .toList();
      logs.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return logs.take(maxLogs).toList(growable: false);
    } on Object {
      return const [];
    }
  }

  Future<void> _write(List<AlarmLog> logs) async {
    final encoded = jsonEncode(logs.map((log) => log.toJson()).toList());
    try {
      if (!await _preferences.setString(logsKey, encoded)) {
        throw StateError('Alarm history write failed');
      }
    } on Object {
      // SharedPreferences updates its in-memory cache before the native write.
      await _preferences.reload();
      rethrow;
    }
  }

  Future<void> add(AlarmLog log) {
    final operation = _writeQueue.then((_) async {
      final existing = load();
      if (existing.any((entry) => entry.id == log.id &&
          entry.kind != 'excuse_pending')) {
        return;
      }
      final logs = [
        log,
        ...existing.where((entry) => entry.id != log.id),
      ].take(maxLogs).toList(growable: false);
      await _write(logs);
    });
    _writeQueue = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }

  Future<void> clear() {
    final operation = _writeQueue.then((_) async {
      await _preferences.remove(logsKey);
    });
    _writeQueue = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }
}
