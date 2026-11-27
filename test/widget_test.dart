import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fox_hound/main.dart';
import 'package:fox_hound/models/app_settings.dart';
import 'package:fox_hound/models/incident.dart';
import 'package:fox_hound/models/test_log.dart';
import 'package:fox_hound/services/alert_service.dart';
import 'package:fox_hound/services/distress_detector.dart';
import 'package:fox_hound/services/places_service.dart';

void main() {
  group('DistressDetector', () {
    late List<String> fired;
    late DistressDetector d;
    late int t;

    void feed(double mag, {int count = 1, int stepMs = 20}) {
      for (var i = 0; i < count; i++) {
        d.processSample(0, 0, mag, nowMs: t);
        t += stepMs;
      }
    }

    setUp(() {
      fired = [];
      d = DistressDetector(onDistress: fired.add);
      t = 100000;
    });

    test('phone at rest does not trigger', () {
      feed(9.81, count: 500);
      expect(fired, isEmpty);
    });

    test('normal walking does not trigger', () {
      for (var i = 0; i < 300; i++) {
        feed(i.isEven ? 8.0 : 12.5);
      }
      expect(fired, isEmpty);
    });

    test('free fall followed by impact = fall', () {
      feed(9.81, count: 50);
      feed(0.6, count: 15); // 300 ms of free fall
      feed(32.0); // impact
      expect(fired, ['Fall detected']);
    });

    test('short free fall (table bump) is ignored', () {
      feed(9.81, count: 50);
      feed(1.0, count: 3); // 60 ms
      feed(15.0);
      feed(9.81, count: 50);
      expect(fired, isEmpty);
    });

    test('three violent spikes within 2 s = struggle', () {
      feed(9.81, count: 50);
      for (var i = 0; i < 3; i++) {
        feed(30.0);
        feed(9.81, count: 15);
      }
      expect(fired, ['Violent movement detected']);
    });

    test('fires once until reset', () {
      feed(9.81, count: 50);
      for (var i = 0; i < 6; i++) {
        feed(30.0);
        feed(9.81, count: 15);
      }
      expect(fired.length, 1);
      d.reset();
      t += 10000;
      for (var i = 0; i < 3; i++) {
        feed(30.0);
        feed(9.81, count: 15);
      }
      expect(fired.length, 2);
    });
  });

  group('AlertService.buildMessage', () {
    test('SOS message has name, link and battery, and is plain ASCII', () {
      final msg = AlertService.buildMessage(
        kind: AlertKind.sos,
        name: 'Achyuth',
        reason: 'Fall detected',
        mapsLink: 'https://maps.google.com/?q=12.9,77.5',
        accuracyMeters: 8,
        battery: 41,
      );
      expect(msg, contains('Achyuth'));
      expect(msg, contains('https://maps.google.com/?q=12.9,77.5'));
      expect(msg, contains('Battery 41%'));
      expect(msg.codeUnits.every((c) => c < 128), isTrue);
    });

    test('Safe Walk messages mention destination and stay ASCII', () {
      final start = AlertService.buildMessage(
        kind: AlertKind.walkStart,
        name: 'Achyuth',
        destination: 'Hostel',
        eta: DateTime(2026, 10, 11, 21, 40),
      );
      final arrived = AlertService.buildMessage(kind: AlertKind.walkArrived, name: 'Achyuth', destination: 'Hostel');
      expect(start, contains('Hostel'));
      expect(start, contains('21:40'));
      expect(arrived, contains('reached Hostel safely'));
      expect((start + arrived).codeUnits.every((c) => c < 128), isTrue);
    });

    test('handles missing location', () {
      final msg = AlertService.buildMessage(kind: AlertKind.sos, name: 'A');
      expect(msg, contains('Location unavailable'));
    });
  });

  group('Alert languages', () {
    const link = 'https://maps.google.com/?q=12.9,77.5';
    for (final lang in SmsLanguage.values) {
      test('${lang.name}: every alert type renders with name and link', () {
        for (final kind in AlertKind.values) {
          final msg = AlertService.buildMessage(
            kind: kind,
            name: 'Achyuth',
            mapsLink: link,
            battery: 9,
            destination: 'Hostel',
            lang: lang,
          );
          expect(msg, contains('Achyuth'), reason: '$kind');
          expect(msg.trim(), isNotEmpty);
          if (kind == AlertKind.sos || kind == AlertKind.lowBattery || kind == AlertKind.liveUpdate) {
            expect(msg, contains(link), reason: '$kind');
          }
        }
      });
    }

    test('Hindi and Kannada SOS still tell contacts to call 112', () {
      for (final lang in [SmsLanguage.hindi, SmsLanguage.kannada]) {
        final msg = AlertService.buildMessage(kind: AlertKind.sos, name: 'A', mapsLink: link, lang: lang);
        expect(msg, contains('112'));
        expect(msg, startsWith('SOS!'));
      }
    });

    test('low-battery text includes the level', () {
      final msg = AlertService.buildMessage(kind: AlertKind.lowBattery, name: 'A', battery: 9, lang: SmsLanguage.english);
      expect(msg, contains('9%'));
    });
  });

  group('TestLog', () {
    test('detection rate and JSON round trip', () {
      final log = TestLog(session: TestSessionType.drop, startedAt: DateTime(2026, 1, 1));
      log.dropsDone = 4;
      log.events.addAll([
        TestEvent(time: DateTime(2026, 1, 1, 0, 1), trigger: 'Fall detected', session: TestSessionType.drop),
        TestEvent(time: DateTime(2026, 1, 1, 0, 2), trigger: 'Fall detected', session: TestSessionType.drop),
        TestEvent(time: DateTime(2026, 1, 1, 0, 3), trigger: 'Fall detected', session: TestSessionType.drop),
      ]);
      expect(log.detectionRate, closeTo(0.75, 0.001));
      final back = TestLog.fromJson(log.toJson());
      expect(back.events.length, 3);
      expect(back.dropsDone, 4);
      expect(log.toCsv().split('\n').first, 'time,session,trigger');
    });
  });

  group('PlacesService', () {
    const sample = '''
    {"elements": [
      {"type": "node", "lat": 12.9200, "lon": 77.5940, "tags": {"amenity": "police", "name": "Far Police Station"}},
      {"type": "way", "center": {"lat": 12.9160, "lon": 77.5945}, "tags": {"amenity": "police", "name": "ಜಯನಗರ", "name:en": "Jayanagar Police Station"}},
      {"type": "node", "lat": 12.9100, "lon": 77.5900, "tags": {"amenity": "hospital", "name": "ಆಸ್ಪತ್ರೆ"}},
      {"type": "node", "lat": 12.9150, "lon": 77.5943, "tags": {"amenity": "cafe", "name": "Not help"}}
    ]}''';

    test('picks the closest police station and hospital', () {
      final help = PlacesService.parse(sample, 12.914964, 77.594321);
      expect(help.police?.name, 'Jayanagar Police Station');
      expect(help.police!.distanceMeters, lessThan(200));
      expect(help.hospital, isNotNull);
    });

    test('never puts non-ASCII names into SMS', () {
      final help = PlacesService.parse(sample, 12.914964, 77.594321);
      expect(help.hospital!.name, 'Hospital'); // Kannada-only name falls back
      final msg = AlertService.buildMessage(kind: AlertKind.nearbyHelp, name: 'Achyuth', nearby: help);
      expect(msg, contains('Jayanagar Police Station'));
      expect(msg.codeUnits.every((c) => c < 128), isTrue);
    });

    test('distance is roughly right', () {
      // ~1.11 km per 0.01 degree of latitude
      final d = PlacesService.distanceMeters(12.90, 77.59, 12.91, 77.59);
      expect(d, inInclusiveRange(1100, 1125));
    });
  });

  group('Incident', () {
    test('keeps contact acknowledgements through JSON', () {
      final inc = Incident(id: '1', time: DateTime(2026, 10, 11), trigger: 'Test', acknowledgedBy: ['Mom (09:41): coming']);
      final back = Incident.fromJson(inc.toJson());
      expect(back.acknowledgedBy, ['Mom (09:41): coming']);
    });
  });

  group('AppSettings', () {
    test('round-trips through JSON', () {
      final s = AppSettings(
        userName: 'Test',
        contacts: const [EmergencyContact(name: 'Mom', phone: '+919999999999')],
        sensitivity: Sensitivity.high,
        pin: '1234',
        duressPin: '4321',
      );
      final copy = s.copy();
      expect(copy.userName, 'Test');
      expect(copy.phoneNumbers, ['+919999999999']);
      expect(copy.sensitivity, Sensitivity.high);
      expect(copy.duressPin, '4321');
    });

    test('ignores contacts without a usable phone number', () {
      final s = AppSettings(contacts: const [
        EmergencyContact(name: 'Empty', phone: ''),
        EmergencyContact(name: 'Ok', phone: '9876543210'),
      ]);
      expect(s.validContacts.map((c) => c.name), ['Ok']);
    });
  });

  testWidgets('first launch shows the setup screen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(FoxHoundApp(settings: AppSettings()));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Set up Fox-Hound'), findsOneWidget);
    expect(find.text('Your name (used in alerts)'), findsOneWidget);
  });
}
