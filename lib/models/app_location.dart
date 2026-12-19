import 'package:flutter/foundation.dart';

enum LocationSource { gps, bundledCity, manualCoordinates, search }

@immutable
class AppLocation {
  const AppLocation({
    required this.latitude,
    required this.longitude,
    required this.cityLabel,
    required this.countryCode,
    required this.countryName,
    this.zone = '',
    this.region = '',
    this.confirmedAt = '',
    this.approximate = false,
    required this.source,
  });

  final double latitude;
  final double longitude;
  final String cityLabel;
  final String countryCode;
  final String countryName;
  final String zone;
  final String region;
  final String confirmedAt;
  final bool approximate;
  final LocationSource source;

  bool get isValid {
    final latValid = latitude.isFinite && latitude >= -90 && latitude <= 90;
    final lngValid =
        longitude.isFinite && longitude >= -180 && longitude <= 180;
    return latValid && lngValid && cityLabel.trim().isNotEmpty;
  }

  Map<String, dynamic> toJson() => {
    'latitude': latitude,
    'longitude': longitude,
    'cityLabel': cityLabel,
    'countryCode': countryCode,
    'countryName': countryName,
    'zone': zone,
    'region': region,
    'confirmedAt': confirmedAt,
    'approximate': approximate,
    'source': source.name,
  };

  static AppLocation? fromJson(Map<String, dynamic>? json) {
    if (json == null) return null;
    final rawLatitude = json['latitude'];
    final rawLongitude = json['longitude'];
    final latitude = rawLatitude is num ? rawLatitude.toDouble() : null;
    final longitude = rawLongitude is num ? rawLongitude.toDouble() : null;
    if (latitude == null || longitude == null) {
      return null;
    }

    final rawCityLabel = json['cityLabel'];
    final cityLabel = rawCityLabel is String ? rawCityLabel.trim() : null;
    if (cityLabel == null || cityLabel.isEmpty) return null;

    final rawCountryCode = json['countryCode'];
    final rawCountryName = json['countryName'];
    final location = AppLocation(
      latitude: latitude,
      longitude: longitude,
      cityLabel: cityLabel,
      countryCode: rawCountryCode is String ? rawCountryCode.toUpperCase() : '',
      countryName: rawCountryName is String ? rawCountryName : '',
      zone: json['zone'] is String ? json['zone'] as String : '',
      region: json['region'] is String ? json['region'] as String : '',
      confirmedAt: json['confirmedAt'] is String ? json['confirmedAt'] as String : '',
      approximate: json['approximate'] is bool ? json['approximate'] as bool : false,
      source: LocationSource.values.firstWhere(
        (source) => source.name == json['source'],
        orElse: () => LocationSource.manualCoordinates,
      ),
    );
    return location.isValid ? location : null;
  }

  AppLocation copyWith({
    double? latitude,
    double? longitude,
    String? cityLabel,
    String? countryCode,
    String? countryName,
    String? zone,
    String? region,
    String? confirmedAt,
    bool? approximate,
    LocationSource? source,
  }) {
    return AppLocation(
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      cityLabel: cityLabel ?? this.cityLabel,
      countryCode: countryCode ?? this.countryCode,
      countryName: countryName ?? this.countryName,
      zone: zone ?? this.zone,
      region: region ?? this.region,
      confirmedAt: confirmedAt ?? this.confirmedAt,
      approximate: approximate ?? this.approximate,
      source: source ?? this.source,
    );
  }
}
