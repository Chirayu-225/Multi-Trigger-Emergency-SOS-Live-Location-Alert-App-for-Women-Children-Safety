import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../config.dart';

class LocationService {
  LocationService._();

  static Position? _lastFix;
  static Position? get lastFix => _lastFix;

  static Future<bool> hasPermission() async {
    try {
      final p = await Geolocator.checkPermission();
      return p == LocationPermission.whileInUse || p == LocationPermission.always;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> requestPermission() async {
    try {
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      return p == LocationPermission.whileInUse || p == LocationPermission.always;
    } catch (e) {
      debugPrint('Location permission error: $e');
      return false;
    }
  }

  /// Best-effort current position: fresh GPS fix within [timeout], else the
  /// last known position, else null. Never throws.
  static Future<Position?> current({Duration timeout = AppConfig.locationTimeout}) async {
    if (!await hasPermission()) return null;
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: timeout,
        ),
      );
      _lastFix = pos;
      return pos;
    } catch (e) {
      debugPrint('GPS fix failed ($e), falling back to last known position');
    }
    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) _lastFix = last;
      return last ?? _lastFix;
    } catch (_) {
      return _lastFix;
    }
  }

  static String mapsLink(Position p) =>
      'https://maps.google.com/?q=${p.latitude.toStringAsFixed(6)},${p.longitude.toStringAsFixed(6)}';
}
