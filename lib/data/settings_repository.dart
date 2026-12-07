import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_settings.dart';

class SettingsRepository {
  SettingsRepository(this._preferences);

  final SharedPreferences _preferences;

  static const settingsKey = 'fajr.settings.v1';

  static Future<SettingsRepository> create() async {
    return SettingsRepository(await SharedPreferences.getInstance());
  }

  AppSettings load() {
    final raw = _preferences.getString(settingsKey);
    if (raw == null) return const AppSettings();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return const AppSettings();
      return AppSettings.fromJson(decoded);
    } on Object {
      return const AppSettings();
    }
  }

  Future<void> save(AppSettings settings) async {
    await _preferences.setString(settingsKey, jsonEncode(settings.toJson()));
  }
}
