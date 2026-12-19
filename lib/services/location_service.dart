import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

import '../models/app_location.dart';

enum LocationFailureKind {
  servicesDisabled,
  permissionDenied,
  permissionDeniedForever,
  timeout,
  unavailable,
}

class LocationException implements Exception {
  const LocationException(this.kind);

  final LocationFailureKind kind;

  String get messageAr => switch (kind) {
    LocationFailureKind.servicesDisabled =>
      'خدمات الموقع متوقّفة. فعّلها أو اختر مدينة يدوياً.',
    LocationFailureKind.permissionDenied =>
      'لم يُسمح بالوصول إلى الموقع. يمكنك اختيار مدينة يدوياً.',
    LocationFailureKind.permissionDeniedForever =>
      'صلاحية الموقع مرفوضة دائماً. افتح الإعدادات أو اختر مدينة يدوياً.',
    LocationFailureKind.timeout =>
      'تعذّر الحصول على موقع خلال الوقت المتوقع. اختر مدينة يدوياً.',
    LocationFailureKind.unavailable =>
      'الموقع غير متاح حالياً. يمكنك استخدام الإحداثيات أو المدينة يدوياً.',
  };
}

Future<void> ensureGpsAccess({
  required Future<LocationPermission> Function() check,
  required Future<LocationPermission> Function() request,
  required Future<bool> Function() enabled,
}) async {
  var permission = await check();
  if (permission == LocationPermission.denied) permission = await request();
  if (permission == LocationPermission.deniedForever) {
    throw const LocationException(LocationFailureKind.permissionDeniedForever);
  }
  if (permission != LocationPermission.always && permission != LocationPermission.whileInUse) {
    throw const LocationException(LocationFailureKind.permissionDenied);
  }
  if (!await enabled()) {
    throw const LocationException(LocationFailureKind.servicesDisabled);
  }
}

bool freshFix(DateTime timestamp, DateTime now) {
  final age = now.difference(timestamp);
  return age >= const Duration(seconds: -10) && age <= const Duration(minutes: 2);
}

bool approximateFix(double accuracy, LocationAccuracyStatus status) =>
    accuracy > 500 || status == LocationAccuracyStatus.reduced;

Future<T> readFix<T>(Future<T> Function() read) async {
  try {
    return await read().timeout(const Duration(seconds: 22));
  } on TimeoutException {
    throw const LocationException(LocationFailureKind.timeout);
  }
}

class LocationService {
  LocationService({Geocoding? geocoding})
    : _geocoding = geocoding ?? Geocoding();

  final Geocoding _geocoding;

  Future<AppLocation> acquireCurrentLocation() async {
    try {
      await ensureGpsAccess(
        check: Geolocator.checkPermission,
        request: Geolocator.requestPermission,
        enabled: Geolocator.isLocationServiceEnabled,
      );

      final position = await readFix(() => Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      ));

      if (!freshFix(position.timestamp, DateTime.now())) {
        throw const LocationException(LocationFailureKind.timeout);
      }
      var approximate = position.accuracy > 500;
      try {
        approximate = approximateFix(position.accuracy, await Geolocator.getLocationAccuracy());
      } on Object {
        // The accuracy estimate remains usable on older providers.
      }
      final fallback = AppLocation(
        approximate: approximate,
        latitude: position.latitude,
        longitude: position.longitude,
        cityLabel: 'موقعك الحالي',
        countryCode: '',
        countryName: '',
        source: LocationSource.gps,
      );
      if (!fallback.isValid) {
        throw const LocationException(LocationFailureKind.unavailable);
      }

      // Reverse geocoding is best-effort only. Prayer calculation never depends
      // on it, and a network/geocoder failure must not discard valid GPS data.
      try {
        final placemarks = await _geocoding
            .placemarkFromCoordinates(
              position.latitude,
              position.longitude,
              locale: const Locale('ar'),
            )
            .timeout(const Duration(seconds: 6));
        if (placemarks.isEmpty) return fallback;
        final place = placemarks.first;
        final city = _firstNonEmpty([
          place.locality,
          place.subAdministrativeArea,
          place.administrativeArea,
        ]);
        return fallback.copyWith(
          cityLabel: city ?? fallback.cityLabel,
          region: place.administrativeArea ?? '',
          countryCode: place.isoCountryCode?.toUpperCase() ?? '',
          countryName: place.country ?? '',
        );
      } on Object {
        return fallback;
      }
    } on LocationException {
      rethrow;
    } on TimeoutException {
      throw const LocationException(LocationFailureKind.timeout);
    } on Object {
      throw const LocationException(LocationFailureKind.unavailable);
    }
  }

  Future<bool> hasLocationPermission() async {
    try {
      final permission = await Geolocator.checkPermission();
      return permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse;
    } on Object {
      return false;
    }
  }

  static String? _firstNonEmpty(List<String?> values) {
    for (final value in values) {
      final trimmed = value?.trim();
      if (trimmed != null && trimmed.isNotEmpty) return trimmed;
    }
    return null;
  }
}
