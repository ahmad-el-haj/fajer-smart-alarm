import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_location.dart';
import '../models/app_settings.dart';
import 'city_catalog.dart';

class SettingsRepository {
  SettingsRepository(this._preferences);

  final SharedPreferences _preferences;

  static const settingsKey = 'fajr.settings.v1';

  static Future<SettingsRepository> create() async {
    return SettingsRepository(await SharedPreferences.getInstance());
  }

  Future<void> recordWindow(DateTime last) async {
    await _preferences.setString('fajr.window.end.utc', last.toUtc().toIso8601String());
  }

  AppSettings load() {
    final raw = _preferences.getString(settingsKey);
    if (raw == null) return const AppSettings();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return const AppSettings();
      final settings = AppSettings.fromJson(decoded);
      final place = settings.location;
      if (place != null && place.zone.isEmpty && place.source == LocationSource.bundledCity) {
        for (final city in CityCatalog.cities) {
          if (city.latitude == place.latitude && city.longitude == place.longitude) {
            return settings.copyWith(location: place.copyWith(zone: city.zone));
          }
        }
      }
      return settings;
    } on Object {
      return const AppSettings();
    }
  }

  Future<void> save(AppSettings settings) async {
    if (!await _preferences.setString(settingsKey, jsonEncode(settings.toJson()))) {
      await _preferences.reload();
      throw StateError('Settings not persisted');
    }
  }
}
