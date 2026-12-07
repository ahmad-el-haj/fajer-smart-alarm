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

class LocationService {
  LocationService({Geocoding? geocoding})
    : _geocoding = geocoding ?? Geocoding();

  final Geocoding _geocoding;

  Future<AppLocation> acquireCurrentLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        throw const LocationException(LocationFailureKind.servicesDisabled);
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        throw const LocationException(
          LocationFailureKind.permissionDeniedForever,
        );
      }
      if (permission == LocationPermission.denied) {
        throw const LocationException(LocationFailureKind.permissionDenied);
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );

      final fallback = AppLocation(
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
