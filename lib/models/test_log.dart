import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum TestSessionType { drop, daily }

class TestEvent {
  TestEvent({required this.time, required this.trigger, required this.session});
  final DateTime time;
  final String trigger;
  final TestSessionType session;

  bool get isMotion => trigger.contains('Fall') || trigger.contains('Violent');

  Map<String, dynamic> toJson() => {'t': time.toIso8601String(), 'trigger': trigger, 'session': session.name};

  factory TestEvent.fromJson(Map<String, dynamic> j) => TestEvent(
        time: DateTime.tryParse((j['t'] as String?) ?? '') ?? DateTime.now(),
        trigger: (j['trigger'] as String?) ?? '',
        session: TestSessionType.values.firstWhere((s) => s.name == j['session'], orElse: () => TestSessionType.daily),
      );
}

/// Data collected in Test mode, used to back up pitch claims with real numbers:
///  * Drop test: tester taps "+1 drop" after each real drop -> detection rate.
///  * Daily activity: carry the phone normally -> false alarms per hour.
class TestLog {
  TestLog({
    this.session = TestSessionType.drop,
    DateTime? startedAt,
    this.dropsDone = 0,
    List<TestEvent>? events,
  })  : startedAt = startedAt ?? DateTime.now(),
        events = events ?? <TestEvent>[];

  static const _prefsKey = 'fh_testlog_v1';

  TestSessionType session;
  DateTime startedAt;
  int dropsDone;
  final List<TestEvent> events;

  List<TestEvent> get sessionEvents => events.where((e) => e.session == session && !e.time.isBefore(startedAt)).toList();

  int get fallsDetected => sessionEvents.where((e) => e.trigger.contains('Fall')).length;

  int get motionAlerts => sessionEvents.where((e) => e.isMotion).length;

  /// Drop test: detected falls / drops performed (0..1), null if no drops yet.
  double? get detectionRate => dropsDone == 0 ? null : (fallsDetected / dropsDone).clamp(0.0, 1.0).toDouble();

  Duration get elapsed => DateTime.now().difference(startedAt);

  /// Daily activity: false motion alerts per hour.
  double get falseAlarmsPerHour {
    final hours = elapsed.inSeconds / 3600.0;
    return hours <= 0 ? 0.0 : motionAlerts / hours;
  }

  void restart(TestSessionType type) {
    session = type;
    startedAt = DateTime.now();
    dropsDone = 0;
  }

  String toCsv() {
    final b = StringBuffer('time,session,trigger\n');
    for (final e in events) {
      b.writeln('${e.time.toIso8601String()},${e.session.name},"${e.trigger.replaceAll('"', "'")}"');
    }
    return b.toString();
  }

  Map<String, dynamic> toJson() => {
        'session': session.name,
        'startedAt': startedAt.toIso8601String(),
        'dropsDone': dropsDone,
        'events': events.map((e) => e.toJson()).toList(),
      };

  factory TestLog.fromJson(Map<String, dynamic> j) => TestLog(
        session: TestSessionType.values.firstWhere((s) => s.name == j['session'], orElse: () => TestSessionType.drop),
        startedAt: DateTime.tryParse((j['startedAt'] as String?) ?? ''),
        dropsDone: (j['dropsDone'] as int?) ?? 0,
        events: ((j['events'] as List?) ?? const [])
            .whereType<Map>()
            .map((m) => TestEvent.fromJson(Map<String, dynamic>.from(m)))
            .toList(),
      );

  static Future<TestLog> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null) return TestLog();
      return TestLog.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (e) {
      debugPrint('Test log load failed: $e');
      return TestLog();
    }
  }

  Future<void> save() async {
    // Keep the newest 500 events.
    if (events.length > 500) events.removeRange(0, events.length - 500);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(toJson()));
  }
}
