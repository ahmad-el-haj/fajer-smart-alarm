import 'dart:convert';
import 'dart:io';

import 'package:timezone/timezone.dart' as tz;

import '../models/app_location.dart';

/// Explicit searches only. No coordinates, identifiers or location history sent.
class PlaceSearch {
  static final _cache = <String, List<AppLocation>>{};
  static DateTime? _last;

  static Future<List<AppLocation>> find(String text) async {
    final query = text.trim();
    if (query.length < 2 || query.length > 100) {
      throw const FormatException('query');
    }
    final cached = _cache[query];
    if (cached != null) return cached;
    final now = DateTime.now();
    if (_last != null && now.difference(_last!).abs().inSeconds < 2) {
      throw StateError('rate');
    }
    _last = now;
    final client = HttpClient();
    try {
      final uri = Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
        'name': query,
        'language': RegExp(r'[ء-ي]').hasMatch(query) ? 'ar' : 'en',
        'count': '30',
      });
      final request = await client.getUrl(uri).timeout(const Duration(seconds: 6));
      final response = await request.close().timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) throw const HttpException('search');
      final body = await utf8.decoder.bind(response).join().timeout(const Duration(seconds: 6));
      final places = parse(jsonDecode(body) as Map<String, dynamic>);
      if (_cache.length >= 32) _cache.remove(_cache.keys.first);
      return _cache[query] = places;
    } finally {
      client.close(force: true);
    }
  }

  static List<AppLocation> parse(Map<String, dynamic> json) {
    final places = <AppLocation>[];
    for (final row in (json['results'] as List? ?? const []).whereType<Map>()) {
      // Country/region centroids must not masquerade as a town.
      if (!row['feature_code'].toString().startsWith('PPL')) continue;
      final zone = row['timezone'];
      if (zone is! String || !tz.timeZoneDatabase.locations.containsKey(zone)) continue;
      final place = AppLocation.fromJson({
        'latitude': row['latitude'], 'longitude': row['longitude'],
        'cityLabel': row['name'], 'countryCode': row['country_code'],
        'countryName': row['country'], 'region': row['admin1'],
        'zone': zone, 'source': LocationSource.search.name,
      });
      if (place != null) places.add(place);
    }
    return places;
  }
}
