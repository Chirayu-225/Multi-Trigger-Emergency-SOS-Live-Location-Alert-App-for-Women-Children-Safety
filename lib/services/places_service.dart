import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class NearbyPlace {
  const NearbyPlace({
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.distanceMeters,
  });

  final String name;
  final double latitude;
  final double longitude;
  final double distanceMeters;

  String get mapsLink =>
      'https://maps.google.com/?q=${latitude.toStringAsFixed(5)},${longitude.toStringAsFixed(5)}';

  String get directionsLink =>
      'https://www.google.com/maps/dir/?api=1&destination=${latitude.toStringAsFixed(6)},${longitude.toStringAsFixed(6)}';

  String get distanceText => distanceMeters < 1000
      ? '${(distanceMeters / 10).round() * 10} m'
      : '${(distanceMeters / 1000).toStringAsFixed(1)} km';
}

class NearbyHelp {
  const NearbyHelp({this.police, this.hospital});
  final NearbyPlace? police;
  final NearbyPlace? hospital;
  bool get isEmpty => police == null && hospital == null;
}

/// Finds the nearest police station and hospital using free OpenStreetMap
/// data (Overpass API). No API key needed. Returns null on any failure so an
/// SOS is never blocked by it.
class PlacesService {
  PlacesService._();

  static const _endpoint = 'https://overpass-api.de/api/interpreter';
  static const int searchRadiusMeters = 5000;

  static NearbyHelp? _cache;
  static double? _cacheLat;
  static double? _cacheLon;
  static DateTime? _cacheAt;

  static Future<NearbyHelp?> nearest(
    double lat,
    double lon, {
    Duration timeout = const Duration(seconds: 7),
  }) async {
    // Re-use a recent result if we haven't moved far (e.g. countdown -> SOS).
    final cached = _cache;
    if (cached != null &&
        _cacheAt != null &&
        DateTime.now().difference(_cacheAt!) < const Duration(minutes: 10) &&
        distanceMeters(lat, lon, _cacheLat!, _cacheLon!) < 300) {
      return cached;
    }
    final query = '[out:json][timeout:10];('
        'nwr(around:$searchRadiusMeters,$lat,$lon)[amenity=police];'
        'nwr(around:$searchRadiusMeters,$lat,$lon)[amenity=hospital];'
        ');out center 80;';
    try {
      final res = await http
          .post(
            Uri.parse(_endpoint),
            headers: {'User-Agent': 'Fox-Hound-safety-app/1.3'},
            body: {'data': query},
          )
          .timeout(timeout);
      if (res.statusCode != 200) {
        debugPrint('Overpass ${res.statusCode}');
        return null;
      }
      final help = parse(res.body, lat, lon);
      _cache = help;
      _cacheLat = lat;
      _cacheLon = lon;
      _cacheAt = DateTime.now();
      return help;
    } catch (e) {
      debugPrint('Nearby lookup failed: $e');
      return null;
    }
  }

  /// Parses an Overpass JSON response and picks the closest of each type.
  static NearbyHelp parse(String body, double lat, double lon) {
    final data = jsonDecode(body) as Map<String, dynamic>;
    final elements = (data['elements'] as List?) ?? const [];
    NearbyPlace? police;
    NearbyPlace? hospital;
    for (final raw in elements.whereType<Map>()) {
      final e = Map<String, dynamic>.from(raw);
      final center = e['center'] is Map ? Map<String, dynamic>.from(e['center'] as Map) : null;
      final pLat = ((e['lat'] ?? center?['lat']) as num?)?.toDouble();
      final pLon = ((e['lon'] ?? center?['lon']) as num?)?.toDouble();
      if (pLat == null || pLon == null) continue;
      final tags = e['tags'] is Map ? Map<String, dynamic>.from(e['tags'] as Map) : <String, dynamic>{};
      final amenity = tags['amenity'];
      final isPolice = amenity == 'police';
      if (!isPolice && amenity != 'hospital') continue;
      final place = NearbyPlace(
        name: _asciiName(tags, isPolice ? 'Police station' : 'Hospital'),
        latitude: pLat,
        longitude: pLon,
        distanceMeters: distanceMeters(lat, lon, pLat, pLon),
      );
      if (isPolice) {
        if (police == null || place.distanceMeters < police.distanceMeters) police = place;
      } else {
        if (hospital == null || place.distanceMeters < hospital.distanceMeters) hospital = place;
      }
    }
    return NearbyHelp(police: police, hospital: hospital);
  }

  /// Prefer English names: a single non-ASCII character (e.g. Kannada script)
  /// would make the SMS switch to UCS-2 and double its length.
  static String _asciiName(Map<String, dynamic> tags, String fallback) {
    bool ascii(String s) => s.codeUnits.every((c) => c < 128);
    for (final key in const ['name:en', 'name', 'official_name', 'short_name']) {
      final v = (tags[key] as String?)?.trim();
      if (v != null && v.isNotEmpty && ascii(v)) {
        return v.length > 40 ? v.substring(0, 40) : v;
      }
    }
    return fallback;
  }

  /// Haversine distance in metres.
  static double distanceMeters(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371000.0;
    double rad(double d) => d * pi / 180;
    final dLat = rad(lat2 - lat1);
    final dLon = rad(lon2 - lon1);
    final a = sin(dLat / 2) * sin(dLat / 2) + cos(rad(lat1)) * cos(rad(lat2)) * sin(dLon / 2) * sin(dLon / 2);
    return 2 * r * atan2(sqrt(a), sqrt(1 - a));
  }
}
