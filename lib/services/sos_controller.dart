import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../config.dart';
import '../models/app_settings.dart';
import '../models/incident.dart';
import '../models/test_log.dart';
import 'alert_service.dart';
import 'distress_detector.dart';
import 'evidence_recorder.dart';
import 'location_service.dart';
import 'native_bridge.dart';
import 'places_service.dart';

enum Phase { idle, countdown, sos, safe }

enum StepStatus { pending, running, done, failed, skipped }

class SosStep {
  SosStep(this.label);
  final String label;
  StepStatus status = StepStatus.pending;
  String? detail;
}

/// A reply from an emergency contact received while an SOS is active.
class ContactAck {
  ContactAck({required this.name, required this.body, required this.time});
  final String name;
  final String body;
  final DateTime time;
}

/// Owns the whole safety state machine:
///
///   idle ──(motion)──► countdown ──(timeout / "unsafe" label)──► sos
///     │                    └──(safe label / notification)──► safe ──► idle
///     └──(voice word / volume x3 / hold button / stealth)──────► sos
///                                         sos ──(PIN)──► idle
///                                         sos ──(duress PIN)──► idle + silent tracking
///   Safe Walk timer expires without check-in ──► countdown
///   Power button x5 (screen locked, background) ──► sos
class SosController extends ChangeNotifier with WidgetsBindingObserver {
  SosController(this._settings);

  AppSettings _settings;
  AppSettings get settings => _settings;

  /// Lets the controller pop dialogs/sub-screens when an alert starts.
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  Phase _phase = Phase.idle;
  Phase get phase => _phase;

  int secondsLeft = 0;
  String triggerReason = '';
  bool get canExtend => secondsLeft < AppConfig.maxCountdownSeconds;

  /// Ordered SOS pipeline steps shown on the SOS screen.
  final Map<String, SosStep> steps = <String, SosStep>{};

  Position? lastPosition;
  int liveUpdatesSent = 0;
  int _liveAttempts = 0;
  DateTime? nextLiveUpdateAt;
  bool get liveTrackingActive => _liveTimer != null;
  bool get silentTrackingActive => _duressMode && liveTrackingActive;

  /// Replies from contacts during the current SOS (newest first).
  final List<ContactAck> acks = <ContactAck>[];

  // ── Safe Walk
  String? safeWalkDestination;
  DateTime? safeWalkEndsAt;
  Timer? _walkTimer;
  bool _walkWarned = false;
  bool get safeWalkActive => safeWalkEndsAt != null;
  Duration get safeWalkRemaining {
    final end = safeWalkEndsAt;
    if (end == null) return Duration.zero;
    final left = end.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  // ── Test mode (triggers are logged, nothing is sent)
  TestLog testLog = TestLog();
  TestEvent? lastTestEvent;
  bool get testMode => _settings.testMode;

  // ── Low battery
  Timer? _batteryTimer;
  bool _lowBatterySent = false;
  static const int lowBatteryThreshold = 10;

  bool voiceListening = false;
  String? voiceStatus;
  bool guardRunning = false;

  bool _started = false;
  bool _inForeground = true;
  bool _duressMode = false;

  /// True once the SOS text has actually been handed to the SMS service for
  /// the current SOS. If the user cancels before that, nothing (not even an
  /// "I'm safe" text) is sent.
  bool _sosSmsStarted = false;

  /// Set by the siren screen. Shaking the phone while the siren plays must not
  /// replace the siren with a fall check-in.
  bool sirenActive = false;

  Timer? _countdownTimer;
  Timer? _liveTimer;
  StreamSubscription<AccelerometerEvent>? _accelSub;
  late final DistressDetector _detector =
      DistressDetector(onDistress: _onMotionDistress, sensitivity: _settings.sensitivity);
  final EvidenceRecorder _recorder = EvidenceRecorder();
  Incident? _incident;
  Future<Position?>? _prefetch;
  Future<NearbyHelp?>? _nearbyPrefetch;

  /// Nearest police station / hospital found for the current SOS.
  NearbyHelp? nearbyHelp;

  // ═══════════════════════════════════════════════════════════
  // LIFECYCLE
  // ═══════════════════════════════════════════════════════════

  Future<void> start() async {
    if (_started) return;
    _started = true;
    AlertService.language = _settings.smsLanguage;
    testLog = await TestLog.load();
    WidgetsBinding.instance.addObserver(this);
    NativeBridge.setEventHandler(_onNativeEvent);
    // App was cold-started by the Quick Settings tile: fire immediately.
    final launchAction = await NativeBridge.takeLaunchAction();
    if (launchAction == 'sos') fireSos('Quick Settings SOS tile');
    await requestPermissions();
    await _applyMonitors();
  }

  Future<void> requestPermissions() async {
    if (NativeBridge.isAndroid) {
      try {
        await [
          Permission.microphone,
          Permission.phone,
          Permission.sms,
          Permission.notification,
        ].request();
      } catch (e) {
        debugPrint('Permission request failed: $e');
      }
    }
    await LocationService.requestPermission();
    if (NativeBridge.isIOS && _settings.recordEvidence) {
      // Ask for the mic now rather than in the middle of an emergency.
      final r = AudioRecorder();
      try {
        await r.hasPermission();
      } catch (_) {
        // Recorder unavailable; evidence recording will just be skipped.
      } finally {
        await r.dispose();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _inForeground = state == AppLifecycleState.resumed;
    if (_inForeground) NativeBridge.cancelDistressAlert();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _countdownTimer?.cancel();
    _liveTimer?.cancel();
    _walkTimer?.cancel();
    _batteryTimer?.cancel();
    _accelSub?.cancel();
    _recorder.stop();
    NativeBridge.stopListening();
    NativeBridge.stopSmsListening();
    super.dispose();
  }

  // ═══════════════════════════════════════════════════════════
  // SETTINGS
  // ═══════════════════════════════════════════════════════════

  Future<void> updateSettings(AppSettings s) async {
    _settings = s;
    AlertService.language = s.smsLanguage;
    await s.save();
    if (_started) await _applyMonitors();
    notifyListeners();
  }

  Future<void> completeOnboarding(AppSettings s) async {
    s.onboarded = true;
    await updateSettings(s);
    await start();
  }

  Future<void> toggleVoice() async {
    _settings.voiceTrigger = !_settings.voiceTrigger;
    await _settings.save();
    await _restartVoice();
  }

  Future<void> toggleMotion() async {
    _settings.motionDetection = !_settings.motionDetection;
    await _settings.save();
    await _applyMonitors();
  }

  // ═══════════════════════════════════════════════════════════
  // MONITORS (motion, voice, volume keys, background service)
  // ═══════════════════════════════════════════════════════════

  Future<void> _applyMonitors() async {
    _detector.sensitivity = _settings.sensitivity;
    if (_settings.motionDetection) {
      // Gravity-INCLUSIVE stream at 50 Hz. The old build used the
      // gravity-free user accelerometer at 12.5 Hz, which made free-fall
      // detection impossible and missed short impact spikes.
      _accelSub ??= accelerometerEventStream(samplingPeriod: const Duration(milliseconds: 20)).listen(
        (e) => _detector.processSample(e.x, e.y, e.z),
        onError: (Object e) => debugPrint('Accelerometer error: $e'),
        cancelOnError: false,
      );
    } else {
      await _accelSub?.cancel();
      _accelSub = null;
    }

    await NativeBridge.setVolumeTrigger(_settings.volumeButtonTrigger);
    await NativeBridge.setPowerTrigger(_settings.powerButtonTrigger);

    _batteryTimer?.cancel();
    _batteryTimer = null;
    if (NativeBridge.isAndroid && _settings.lowBatteryAlert) {
      _batteryTimer = Timer.periodic(const Duration(minutes: 2), (_) => _checkBattery());
      _checkBattery();
    }

    if (_phase == Phase.idle) await _restartVoice();

    if (NativeBridge.isAndroid && _settings.backgroundGuard) {
      guardRunning = await NativeBridge.startGuard();
    } else {
      await NativeBridge.stopGuard();
      guardRunning = false;
    }
    notifyListeners();
  }

  Future<void> _restartVoice() async {
    if (!NativeBridge.isAndroid) {
      voiceListening = false;
      voiceStatus = 'Voice trigger is available on Android';
      notifyListeners();
      return;
    }
    if (!_settings.voiceTrigger || _settings.safeWord.trim().isEmpty) {
      await NativeBridge.stopListening();
      voiceListening = false;
      voiceStatus = null;
      notifyListeners();
      return;
    }
    if (!await NativeBridge.isSpeechAvailable()) {
      voiceListening = false;
      voiceStatus = 'Speech recognition is not available on this phone';
      notifyListeners();
      return;
    }
    await NativeBridge.startListening(
      phrase: _settings.safeWord.trim(),
      silent: _settings.silentListening,
    );
    voiceListening = true;
    voiceStatus = null;
    notifyListeners();
  }

  Future<void> _stopVoice() async {
    await NativeBridge.stopListening();
    voiceListening = false;
  }

  void _onNativeEvent(String event, String? data) {
    switch (event) {
      case 'wakeTriggered':
        voiceListening = false;
        if (_phase == Phase.idle || _phase == Phase.countdown) {
          fireSos('Codeword "${_settings.safeWord.trim()}" heard');
        }
        break;
      case 'wakeError':
        voiceStatus = data;
        if ((data ?? '').toLowerCase().contains('permission') ||
            (data ?? '').toLowerCase().contains('not available')) {
          voiceListening = false;
        }
        notifyListeners();
        break;
      case 'wakeStatus':
        if (!voiceListening && _phase == Phase.idle && _settings.voiceTrigger) {
          voiceListening = true;
          voiceStatus = null;
          notifyListeners();
        }
        break;
      case 'volumeTrigger':
        if (_phase == Phase.idle || _phase == Phase.countdown) {
          fireSos('Volume-button SOS');
        }
        break;
      case 'powerTrigger':
        if (_settings.powerButtonTrigger && (_phase == Phase.idle || _phase == Phase.countdown)) {
          fireSos('Power-button SOS (phone locked)');
        }
        break;
      case 'smsReceived':
        _onSmsReceived(data);
        break;
      case 'tileTrigger':
        if (_phase == Phase.idle || _phase == Phase.countdown) {
          fireSos('Quick Settings SOS tile');
        }
        break;
      case 'notificationAction':
        if (data == 'safe' && _phase == Phase.countdown) markSafe();
        if (data == 'sos' && (_phase == Phase.idle || _phase == Phase.countdown)) {
          fireSos('Quick Settings SOS tile');
        }
        break;
    }
  }

  void _onMotionDistress(String reason) {
    if (_phase != Phase.idle || sirenActive) return;
    startCountdown(reason);
  }

  // ═══════════════════════════════════════════════════════════
  // TEST MODE
  // ═══════════════════════════════════════════════════════════

  /// Records a trigger instead of acting on it.
  void _logTest(String trigger) {
    final e = TestEvent(time: DateTime.now(), trigger: trigger, session: testLog.session);
    testLog.events.add(e);
    lastTestEvent = e;
    testLog.save();
    HapticFeedback.mediumImpact();
    NativeBridge.vibrate(const [0, 150, 100, 150]);
    _detector.reset(); // re-arm (the 5 s cooldown still applies)
    notifyListeners();
  }

  Future<void> setTestMode(bool on) async {
    _settings.testMode = on;
    await _settings.save();
    notifyListeners();
  }

  void startTestSession(TestSessionType type) {
    testLog.restart(type);
    lastTestEvent = null;
    testLog.save();
    notifyListeners();
  }

  void addTestDrop() {
    testLog.dropsDone++;
    testLog.save();
    HapticFeedback.selectionClick();
    notifyListeners();
  }

  Future<void> clearTestLog() async {
    testLog = TestLog(session: testLog.session);
    lastTestEvent = null;
    await testLog.save();
    notifyListeners();
  }

  // ═══════════════════════════════════════════════════════════
  // LOW BATTERY
  // ═══════════════════════════════════════════════════════════

  /// Once per discharge: at <=10% (not charging) contacts get the last known
  /// location, so if the phone dies they still know where she was.
  Future<void> _checkBattery() async {
    final level = await NativeBridge.batteryLevel();
    if (level == null) return;
    final charging = await NativeBridge.isCharging();
    if (charging || level > lowBatteryThreshold + 10) {
      _lowBatterySent = false;
      return;
    }
    if (_lowBatterySent || level > lowBatteryThreshold) return;
    if (testMode || _settings.phoneNumbers.isEmpty || _phase == Phase.sos) return;
    _lowBatterySent = true;
    final pos = await LocationService.current();
    if (pos != null) lastPosition = pos;
    final fix = lastPosition;
    await AlertService.sendSms(
      _settings.phoneNumbers,
      AlertService.buildMessage(
        kind: AlertKind.lowBattery,
        name: _settings.displayName,
        battery: level,
        mapsLink: fix == null ? null : LocationService.mapsLink(fix),
        accuracyMeters: fix?.accuracy,
      ),
      allowComposer: false, // runs in the background
    );
  }

  // ═══════════════════════════════════════════════════════════
  // COUNTDOWN
  // ═══════════════════════════════════════════════════════════

  void startCountdown(String reason) {
    if (_phase != Phase.idle) return;
    if (testMode) {
      _logTest(reason);
      return;
    }
    triggerReason = reason;
    secondsLeft = _settings.countdownSeconds.clamp(5, AppConfig.maxCountdownSeconds).toInt();
    _phase = Phase.countdown;
    _popToRoot();
    _prefetch = LocationService.current(); // warm up GPS while the user decides
    _nearbyPrefetch = _prefetch!.then<NearbyHelp?>(
      (p) => p == null ? null : PlacesService.nearest(p.latitude, p.longitude),
    );
    NativeBridge.vibrate(const [0, 500, 200, 500]);
    if (!_inForeground) NativeBridge.showDistressAlert(secondsLeft);

    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      secondsLeft--;
      if (secondsLeft <= 0) {
        _countdownTimer?.cancel();
        _countdownTimer = null;
        fireSos(triggerReason);
        return;
      }
      if (secondsLeft % 5 == 0) NativeBridge.vibrate(const [0, 250]);
      notifyListeners();
    });
    notifyListeners();
  }

  void extendCountdown() {
    if (_phase != Phase.countdown || !canExtend) return;
    HapticFeedback.selectionClick();
    secondsLeft = (secondsLeft + 10).clamp(0, AppConfig.maxCountdownSeconds).toInt();
    notifyListeners();
  }

  Future<void> markSafe() async {
    if (_phase != Phase.countdown) return;
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _prefetch = null;
    _nearbyPrefetch = null;
    HapticFeedback.mediumImpact();
    await NativeBridge.cancelDistressAlert();
    _phase = Phase.safe;
    notifyListeners();
    await IncidentStore.upsert(Incident(
      id: _newId(),
      time: DateTime.now(),
      trigger: triggerReason,
      outcome: 'Cancelled - user was safe',
    ));
  }

  /// From the "You are safe" screen back to monitoring.
  Future<void> backToIdle() async {
    _phase = Phase.idle;
    steps.clear();
    _detector.reset();
    notifyListeners();
    await _restartVoice();
  }

  // ═══════════════════════════════════════════════════════════
  // SOS PIPELINE
  // ═══════════════════════════════════════════════════════════

  /// [reveal] = false keeps any covering screen (e.g. the black stealth
  /// screen) in place so an onlooker sees nothing change.
  Future<void> fireSos(String reason, {bool reveal = true}) async {
    if (_phase == Phase.sos) return;
    if (testMode) {
      _logTest(reason);
      // The voice recognizer stops itself after a hit; start it again.
      if (_phase == Phase.idle) _restartVoice();
      return;
    }
    _countdownTimer?.cancel();
    _countdownTimer = null;
    NativeBridge.cancelDistressAlert();
    _stopLiveTracking();
    _endSafeWalk(); // the SOS supersedes any running Safe Walk
    _duressMode = false;
    triggerReason = reason;
    _phase = Phase.sos;
    if (reveal) {
      _popToRoot();
      HapticFeedback.heavyImpact();
      NativeBridge.vibrate(const [0, 800]);
    } else {
      HapticFeedback.lightImpact();
    }

    // Create the incident before the first await so a quick "I'm safe" can
    // cancel this exact SOS (see [stillActive]).
    final incident = Incident(id: _newId(), time: DateTime.now(), trigger: reason, outcome: 'SOS sent');
    _incident = incident;
    _sosSmsStarted = false;
    // False once the user resolved this SOS (PIN / duress) while the pipeline
    // was still awaiting GPS, SMS, the recorder or the call. Without this check
    // a cancel during the GPS wait still sent the SOS afterwards and started
    // 30 min of live tracking with no screen to stop it.
    bool stillActive() => _phase == Phase.sos && identical(_incident, incident);

    final s = _settings;
    final primary = s.primaryContact;
    steps
      ..clear()
      ..['location'] = SosStep('GPS location')
      ..['sms'] = SosStep('SMS to ${s.validContacts.length} contact(s)')
      ..['nearby'] = SosStep('Nearest police & hospital')
      ..['email'] = SosStep('Email alert')
      ..['record'] = SosStep('Audio evidence')
      ..['call'] = SosStep(primary == null ? 'Emergency call' : 'Call ${primary.name.isEmpty ? primary.phone : primary.name}')
      ..['live'] = SosStep('Live location updates');
    notifyListeners();

    acks.clear();

    // Free the microphone for evidence recording.
    await _stopVoice();

    // 1 ── Location
    _set('location', StepStatus.running, 'Waiting for GPS...');
    final pos = await (_prefetch ?? LocationService.current());
    _prefetch = null;
    lastPosition = pos ?? LocationService.lastFix;
    final fix = lastPosition;
    if (fix != null) {
      incident.latitude = fix.latitude;
      incident.longitude = fix.longitude;
      _set('location', StepStatus.done,
          '${fix.latitude.toStringAsFixed(5)}, ${fix.longitude.toStringAsFixed(5)} (+/-${fix.accuracy.round()} m)');
    } else {
      _set('location', StepStatus.failed, 'No GPS fix - alert sent without location');
    }
    final link = fix == null ? null : LocationService.mapsLink(fix);
    final battery = await NativeBridge.batteryLevel();
    if (!stillActive()) return; // cancelled while waiting for GPS
    final message = AlertService.buildMessage(
      kind: AlertKind.sos,
      name: s.displayName,
      reason: reason,
      mapsLink: link,
      accuracyMeters: fix?.accuracy,
      battery: battery,
    );

    // 2 ── SMS
    if (s.phoneNumbers.isEmpty) {
      _set('sms', StepStatus.skipped, 'No emergency contacts saved');
    } else {
      _set('sms', StepStatus.running);
      _sosSmsStarted = true;
      final n = await AlertService.sendSms(s.phoneNumbers, message);
      incident.smsSent = n;
      _set('sms', n > 0 ? StepStatus.done : StepStatus.failed,
          n > 0 ? (NativeBridge.isAndroid ? 'Sent to $n contact(s)' : 'Opened Messages - tap Send') : 'Could not send SMS');
    }
    if (!stillActive()) {
      await IncidentStore.upsert(incident); // _incident may already be cleared
      return;
    }

    // Listen for replies so the user sees that help is coming.
    if (NativeBridge.isAndroid && s.phoneNumbers.isNotEmpty) {
      await NativeBridge.startSmsListening();
    }

    // 2b ── Nearest police station & hospital. Runs in parallel and never
    // delays the SOS; contacts get a follow-up SMS when it's found.
    nearbyHelp = null;
    if (fix == null) {
      _set('nearby', StepStatus.skipped, 'Needs a GPS fix');
      _nearbyPrefetch = null;
    } else {
      _set('nearby', StepStatus.running, 'Searching nearby...');
      final lookup = _nearbyPrefetch ?? PlacesService.nearest(fix.latitude, fix.longitude);
      _nearbyPrefetch = null;
      lookup.then((help) => _onNearbyHelp(help, incident));
    }

    // 3 ── Email (runs in parallel)
    if (s.alertEmail.trim().isEmpty) {
      _set('email', StepStatus.skipped, 'No email configured');
    } else {
      _set('email', StepStatus.running);
      AlertService.sendEmail(
        toEmail: s.alertEmail,
        userName: s.displayName,
        message: message,
        mapsLink: link,
      ).then((ok) {
        incident.emailSent = ok;
        _set('email', ok ? StepStatus.done : StepStatus.failed, ok ? 'Sent to ${s.alertEmail.trim()}' : 'Email failed');
        _saveIncident();
      });
    }

    // 4 ── Evidence recording
    if (!stillActive()) return;
    if (!s.recordEvidence) {
      _set('record', StepStatus.skipped, 'Turned off in settings');
    } else {
      _set('record', StepStatus.running);
      final path = await _recorder.start(AppConfig.evidenceDuration);
      incident.recordingPath = path;
      _set('record', path != null ? StepStatus.done : StepStatus.failed,
          path != null ? 'Recording ${AppConfig.evidenceDuration.inSeconds}s clip to this phone' : 'Microphone unavailable');
    }

    // 5 ── Call
    if (!stillActive()) {
      await IncidentStore.upsert(incident); // _incident may already be cleared
      return;
    }
    if (!s.autoCall) {
      _set('call', StepStatus.skipped, 'Auto-call off - use the button below');
    } else if (primary == null) {
      _set('call', StepStatus.skipped, 'No contact to call');
    } else if (!NativeBridge.isAndroid) {
      _set('call', StepStatus.skipped, 'Tap "Call" below');
    } else {
      _set('call', StepStatus.running);
      final ok = await AlertService.call(primary.phone);
      incident.callPlaced = ok;
      _set('call', ok ? StepStatus.done : StepStatus.failed, ok ? 'Call started' : 'Could not start call');
    }

    // 6 ── Live tracking
    if (!stillActive()) {
      await IncidentStore.upsert(incident); // _incident may already be cleared
      return;
    }
    if (!s.liveTracking) {
      _set('live', StepStatus.skipped, 'Turned off in settings');
    } else if (s.phoneNumbers.isEmpty) {
      _set('live', StepStatus.skipped, 'No contacts');
    } else if (!NativeBridge.isAndroid) {
      _set('live', StepStatus.skipped, 'Automatic updates need Android');
    } else {
      _startLiveTracking();
      _set('live', StepStatus.running,
          'Every ${AppConfig.liveUpdateInterval.inMinutes} min for up to ${AppConfig.maxLiveUpdates * AppConfig.liveUpdateInterval.inMinutes} min');
    }

    await _saveIncident();
  }

  Future<void> _onNearbyHelp(NearbyHelp? help, Incident incident) async {
    // Ignore late results from an SOS that has already ended.
    if (_phase != Phase.sos || !identical(_incident, incident)) return;
    if (help == null || help.isEmpty) {
      _set('nearby', StepStatus.failed, 'Could not look up nearby places (no internet?)');
      return;
    }
    nearbyHelp = help;
    final found = [
      if (help.police != null) 'Police ${help.police!.distanceText}',
      if (help.hospital != null) 'Hospital ${help.hospital!.distanceText}',
    ].join(' - ');
    final s = _settings;
    if (NativeBridge.isAndroid && s.phoneNumbers.isNotEmpty) {
      final n = await AlertService.sendSms(
        s.phoneNumbers,
        AlertService.buildMessage(kind: AlertKind.nearbyHelp, name: s.displayName, nearby: help),
        allowComposer: false, // follow-up only; never interrupt the SOS screen
      );
      _set('nearby', n > 0 ? StepStatus.done : StepStatus.failed,
          n > 0 ? 'Sent to contacts: $found' : 'Found $found (SMS failed)');
    } else {
      _set('nearby', StepStatus.done, found);
    }
  }

  Future<bool> callPrimary() async {
    final c = _settings.primaryContact;
    if (c == null) return false;
    return AlertService.call(c.phone);
  }

  /// Leaves the SOS screen. With [duress] the UI looks normal but tracking
  /// continues silently and contacts get a "not safe" message.
  Future<void> resolveSos({bool duress = false}) async {
    if (_phase != Phase.sos) return;
    final s = _settings;
    final inc = _incident;
    final link = lastPosition == null ? null : LocationService.mapsLink(lastPosition!);

    if (duress) {
      _duressMode = true;
      if (_liveTimer == null && s.phoneNumbers.isNotEmpty && NativeBridge.isAndroid) {
        _startLiveTracking();
      }
      if (NativeBridge.isAndroid && s.phoneNumbers.isNotEmpty) {
        // Android only: on iOS this would open a visible composer. Never fall
        // back to the composer here either - the attacker is watching.
        AlertService.sendSms(
          s.phoneNumbers,
          AlertService.buildMessage(kind: AlertKind.duress, name: s.displayName, mapsLink: link),
          allowComposer: false,
        );
      }
      inc?.outcome = 'Duress code used - silent tracking continued';
    } else {
      _stopLiveTracking();
      await _recorder.stop();
      // Only send "I'm safe" if contacts actually received (or are receiving)
      // the SOS. A cancel during the GPS wait sends nothing at all.
      if (_sosSmsStarted && s.phoneNumbers.isNotEmpty) {
        AlertService.sendSms(
          s.phoneNumbers,
          AlertService.buildMessage(kind: AlertKind.safe, name: s.displayName),
        );
      }
      inc?.outcome = _sosSmsStarted ? 'Resolved - user marked safe' : 'Cancelled before the alert was sent';
    }
    _sosSmsStarted = false;
    await _saveIncident();
    if (!duress) _incident = null;
    await NativeBridge.stopSmsListening();
    acks.clear();
    nearbyHelp = null;

    _phase = Phase.idle;
    steps.clear();
    _detector.reset();
    notifyListeners();
    await _restartVoice();
  }

  /// Ends tracking started by a duress code (from Settings, behind the real PIN).
  Future<void> stopSilentTracking() async {
    _stopLiveTracking();
    _duressMode = false;
    _incident?.outcome = 'Duress tracking stopped by user';
    await _saveIncident();
    _incident = null;
    notifyListeners();
  }

  Future<int> sendTestAlert() async {
    final msg = AlertService.buildMessage(kind: AlertKind.test, name: _settings.displayName);
    return AlertService.sendSms(_settings.phoneNumbers, msg);
  }

  // ═══════════════════════════════════════════════════════════
  // CONTACT ACKNOWLEDGEMENT
  // ═══════════════════════════════════════════════════════════

  static String _last10(String phone) {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.length > 10 ? digits.substring(digits.length - 10) : digits;
  }

  void _onSmsReceived(String? json) {
    if (_phase != Phase.sos || json == null) return;
    String from = '';
    String body = '';
    try {
      final m = jsonDecode(json) as Map<String, dynamic>;
      from = (m['from'] as String?) ?? '';
      body = ((m['body'] as String?) ?? '').trim();
    } catch (_) {
      return;
    }
    final key = _last10(from);
    if (key.length < 6) return;
    EmergencyContact? match;
    for (final c in _settings.validContacts) {
      if (_last10(c.phone) == key) {
        match = c;
        break;
      }
    }
    if (match == null) return; // ignore SMS from anyone else
    final name = match.name.isEmpty ? match.phone : match.name;
    final ack = ContactAck(name: name, body: body, time: DateTime.now());
    acks.insert(0, ack);
    HapticFeedback.heavyImpact();
    NativeBridge.vibrate(const [0, 200, 120, 200]);
    final inc = _incident;
    if (inc != null) {
      final t = '${ack.time.hour.toString().padLeft(2, '0')}:${ack.time.minute.toString().padLeft(2, '0')}';
      inc.acknowledgedBy.add('$name ($t): ${body.length > 60 ? '${body.substring(0, 60)}...' : body}');
      _saveIncident();
    }
    notifyListeners();
  }

  // ═══════════════════════════════════════════════════════════
  // SAFE WALK
  // ═══════════════════════════════════════════════════════════

  /// Starts a timed journey. If the user doesn't check in before the timer
  /// runs out, the normal check-in countdown starts and then the SOS.
  Future<void> startSafeWalk(String destination, Duration duration) async {
    final dest = destination.trim().isEmpty ? 'destination' : destination.trim();
    safeWalkDestination = dest;
    safeWalkEndsAt = DateTime.now().add(duration);
    // Short (demo) walks skip the 2-minute warning buzz.
    _walkWarned = duration <= const Duration(minutes: 3);
    _walkTimer?.cancel();
    _walkTimer = Timer.periodic(const Duration(seconds: 1), (_) => _tickSafeWalk());
    notifyListeners();

    if (!testMode && _settings.safeWalkNotifyContacts && _settings.phoneNumbers.isNotEmpty) {
      final pos = await LocationService.current();
      if (pos != null) lastPosition = pos;
      await AlertService.sendSms(
        _settings.phoneNumbers,
        AlertService.buildMessage(
          kind: AlertKind.walkStart,
          name: _settings.displayName,
          destination: dest,
          eta: safeWalkEndsAt,
          mapsLink: pos == null ? null : LocationService.mapsLink(pos),
        ),
      );
    }
  }

  void extendSafeWalk(Duration extra) {
    final end = safeWalkEndsAt;
    if (end == null) return;
    safeWalkEndsAt = end.add(extra);
    _walkWarned = safeWalkRemaining <= const Duration(minutes: 2);
    HapticFeedback.selectionClick();
    notifyListeners();
  }

  /// "I've arrived". With [duress] the walk ends normally on screen but a
  /// silent alert and live tracking start in the background.
  Future<void> arriveSafeWalk({bool duress = false}) async {
    final dest = safeWalkDestination;
    if (!safeWalkActive) return;
    _endSafeWalk();
    notifyListeners();
    if (duress) {
      await silentDuressAlert('Duress code at Safe Walk check-in ($dest)');
      return;
    }
    if (!testMode && _settings.safeWalkNotifyContacts && _settings.phoneNumbers.isNotEmpty) {
      await AlertService.sendSms(
        _settings.phoneNumbers,
        AlertService.buildMessage(kind: AlertKind.walkArrived, name: _settings.displayName, destination: dest),
      );
    }
  }

  void _tickSafeWalk() {
    final end = safeWalkEndsAt;
    if (end == null) return;
    final left = end.difference(DateTime.now());
    if (left <= Duration.zero) {
      final dest = safeWalkDestination;
      _endSafeWalk();
      if (_phase == Phase.idle) {
        startCountdown('Safe Walk to $dest - no check-in');
      } else {
        notifyListeners();
      }
      return;
    }
    if (!_walkWarned && left <= const Duration(minutes: 2)) {
      _walkWarned = true;
      NativeBridge.vibrate(const [0, 400, 200, 400, 200, 400]);
    }
    notifyListeners();
  }

  void _endSafeWalk() {
    _walkTimer?.cancel();
    _walkTimer = null;
    safeWalkEndsAt = null;
    safeWalkDestination = null;
    _walkWarned = false;
  }

  /// Duress without an active SOS screen: warn contacts and start live
  /// tracking, while the UI stays on the normal home screen.
  Future<void> silentDuressAlert(String reason) async {
    if (testMode) {
      _logTest(reason);
      return;
    }
    final s = _settings;
    _stopLiveTracking();
    final inc = Incident(
      id: _newId(),
      time: DateTime.now(),
      trigger: reason,
      outcome: 'Duress code used - silent tracking started',
    );
    _incident = inc;
    _duressMode = true;
    final pos = await LocationService.current();
    if (pos != null) lastPosition = pos;
    final fix = lastPosition;
    if (fix != null) {
      inc.latitude = fix.latitude;
      inc.longitude = fix.longitude;
    }
    if (NativeBridge.isAndroid && s.phoneNumbers.isNotEmpty) {
      inc.smsSent = await AlertService.sendSms(
        s.phoneNumbers,
        AlertService.buildMessage(
          kind: AlertKind.duress,
          name: s.displayName,
          mapsLink: fix == null ? null : LocationService.mapsLink(fix),
          accuracyMeters: fix?.accuracy,
        ),
        allowComposer: false,
      );
      // Always track under duress: the duress text promises "Live updates
      // continue", so this must not depend on the live-tracking setting.
      _startLiveTracking();
    }
    await _saveIncident();
    notifyListeners();
  }

  // ═══════════════════════════════════════════════════════════
  // LIVE TRACKING
  // ═══════════════════════════════════════════════════════════

  void _startLiveTracking() {
    _liveTimer?.cancel();
    liveUpdatesSent = 0;
    _liveAttempts = 0;
    nextLiveUpdateAt = DateTime.now().add(AppConfig.liveUpdateInterval);
    _liveTimer = Timer.periodic(AppConfig.liveUpdateInterval, (_) => _sendLiveUpdate());
  }

  Future<void> _sendLiveUpdate() async {
    if (_liveAttempts >= AppConfig.maxLiveUpdates) {
      _stopLiveTracking();
      _duressMode = false;
      steps['live']
        ?..status = StepStatus.done
        ..detail = 'Finished - $liveUpdatesSent update(s) sent';
      notifyListeners();
      return;
    }
    _liveAttempts++;
    final pos = await LocationService.current();
    if (pos != null) lastPosition = pos;
    final fix = lastPosition;
    final battery = await NativeBridge.batteryLevel();
    final msg = AlertService.buildMessage(
      kind: AlertKind.liveUpdate,
      name: _settings.displayName,
      mapsLink: fix == null ? null : LocationService.mapsLink(fix),
      accuracyMeters: fix?.accuracy,
      battery: battery,
      updateNumber: _liveAttempts,
    );
    // No composer fallback: this fires every 2 min, often in the background or
    // during duress, where a Messages window popping up would give it away.
    final n = await AlertService.sendSms(_settings.phoneNumbers, msg, allowComposer: false);
    if (n > 0) liveUpdatesSent++;
    nextLiveUpdateAt = DateTime.now().add(AppConfig.liveUpdateInterval);
    final inc = _incident;
    if (inc != null) {
      inc.liveUpdates = liveUpdatesSent;
      if (fix != null) {
        inc.latitude = fix.latitude;
        inc.longitude = fix.longitude;
      }
      await _saveIncident();
    }
    steps['live']?.detail =
        '$liveUpdatesSent sent - every ${AppConfig.liveUpdateInterval.inMinutes} min';
    notifyListeners();
  }

  void _stopLiveTracking() {
    _liveTimer?.cancel();
    _liveTimer = null;
    nextLiveUpdateAt = null;
  }

  // ═══════════════════════════════════════════════════════════
  // HELPERS
  // ═══════════════════════════════════════════════════════════

  void _set(String key, StepStatus status, [String? detail]) {
    final step = steps[key];
    if (step == null) return;
    step.status = status;
    if (detail != null) step.detail = detail;
    notifyListeners();
  }

  Future<void> _saveIncident() async {
    final inc = _incident;
    if (inc != null) await IncidentStore.upsert(inc);
  }

  void _popToRoot() {
    navigatorKey.currentState?.popUntil((route) => route.isFirst);
  }

  String _newId() => DateTime.now().microsecondsSinceEpoch.toString();
}
