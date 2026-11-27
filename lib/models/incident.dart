import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One distress event: what triggered it, what was sent, how it ended.
class Incident {
  final String id;
  final DateTime time;
  final String trigger;
  String outcome;
  double? latitude;
  double? longitude;
  int smsSent;
  int liveUpdates;
  bool emailSent;
  bool callPlaced;
  String? recordingPath;

  /// Contacts who replied to the SOS ("Mom (09:41): coming").
  List<String> acknowledgedBy;

  Incident({
    required this.id,
    required this.time,
    required this.trigger,
    this.outcome = 'In progress',
    this.latitude,
    this.longitude,
    this.smsSent = 0,
    this.liveUpdates = 0,
    this.emailSent = false,
    this.callPlaced = false,
    this.recordingPath,
    List<String>? acknowledgedBy,
  }) : acknowledgedBy = acknowledgedBy ?? <String>[];

  bool get hasLocation => latitude != null && longitude != null;

  String? get mapsUrl => hasLocation
      ? 'https://maps.google.com/?q=${latitude!.toStringAsFixed(6)},${longitude!.toStringAsFixed(6)}'
      : null;

  Map<String, dynamic> toJson() => {
        'id': id,
        'time': time.toIso8601String(),
        'trigger': trigger,
        'outcome': outcome,
        'lat': latitude,
        'lng': longitude,
        'smsSent': smsSent,
        'liveUpdates': liveUpdates,
        'emailSent': emailSent,
        'callPlaced': callPlaced,
        'recordingPath': recordingPath,
        'acknowledgedBy': acknowledgedBy,
      };

  factory Incident.fromJson(Map<String, dynamic> j) => Incident(
        id: (j['id'] as String?) ?? '',
        time: DateTime.tryParse((j['time'] as String?) ?? '') ?? DateTime.now(),
        trigger: (j['trigger'] as String?) ?? 'Unknown',
        outcome: (j['outcome'] as String?) ?? '',
        latitude: (j['lat'] as num?)?.toDouble(),
        longitude: (j['lng'] as num?)?.toDouble(),
        smsSent: (j['smsSent'] as int?) ?? 0,
        liveUpdates: (j['liveUpdates'] as int?) ?? 0,
        emailSent: (j['emailSent'] as bool?) ?? false,
        callPlaced: (j['callPlaced'] as bool?) ?? false,
        recordingPath: j['recordingPath'] as String?,
        acknowledgedBy: ((j['acknowledgedBy'] as List?) ?? const []).map((e) => e.toString()).toList(),
      );
}

class IncidentStore {
  IncidentStore._();

  static const _prefsKey = 'fh_incidents_v1';
  static const _maxStored = 50;

  static Future<List<Incident>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null) return [];
      return (jsonDecode(raw) as List)
          .whereType<Map>()
          .map((m) => Incident.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } catch (e) {
      debugPrint('Incident load failed: $e');
      return [];
    }
  }

  /// Inserts or replaces [incident] (matched by id), newest first.
  static Future<void> upsert(Incident incident) async {
    final all = await load();
    all.removeWhere((i) => i.id == incident.id);
    all.insert(0, incident);
    if (all.length > _maxStored) all.removeRange(_maxStored, all.length);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(all.map((i) => i.toJson()).toList()));
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
  }
}
