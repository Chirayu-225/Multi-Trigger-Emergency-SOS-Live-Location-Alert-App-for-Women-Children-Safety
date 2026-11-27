import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class EmergencyContact {
  final String name;
  final String phone;

  const EmergencyContact({required this.name, required this.phone});

  bool get isValid => phone.replaceAll(RegExp(r'[^0-9+]'), '').length >= 6;

  Map<String, dynamic> toJson() => {'name': name, 'phone': phone};

  factory EmergencyContact.fromJson(Map<String, dynamic> j) => EmergencyContact(
        name: (j['name'] as String?) ?? '',
        phone: (j['phone'] as String?) ?? '',
      );
}

enum Sensitivity { low, medium, high }

/// Language of the SMS alerts sent to contacts.
enum SmsLanguage { english, hindi, kannada }

/// Everything the user configures. Persisted as JSON in SharedPreferences.
class AppSettings {
  static const _prefsKey = 'fh_settings_v1';

  bool onboarded;
  String userName;
  List<EmergencyContact> contacts;
  String alertEmail;

  // Triggers
  bool motionDetection;
  Sensitivity sensitivity;
  bool voiceTrigger;
  String safeWord;
  bool silentListening;
  bool volumeButtonTrigger;
  bool powerButtonTrigger;
  bool backgroundGuard;

  // Safe Walk
  bool safeWalkNotifyContacts;

  // Alerts
  SmsLanguage smsLanguage;
  bool lowBatteryAlert;

  /// Test mode: triggers are logged but nothing is sent or called.
  bool testMode;

  // Countdown (disguised)
  int countdownSeconds;
  String safeLabel;
  String unsafeLabel;

  // SOS actions
  bool autoCall;
  bool liveTracking;
  bool recordEvidence;

  // Security
  String pin;
  String duressPin;

  AppSettings({
    this.onboarded = false,
    this.userName = '',
    List<EmergencyContact>? contacts,
    this.alertEmail = '',
    this.motionDetection = true,
    this.sensitivity = Sensitivity.medium,
    this.voiceTrigger = true,
    this.safeWord = 'samosa',
    this.silentListening = true,
    this.volumeButtonTrigger = true,
    this.powerButtonTrigger = true,
    this.backgroundGuard = true,
    this.safeWalkNotifyContacts = true,
    this.smsLanguage = SmsLanguage.english,
    this.lowBatteryAlert = true,
    this.testMode = false,
    this.countdownSeconds = 20,
    this.safeLabel = 'Call Mom',
    this.unsafeLabel = 'Order Pizza',
    this.autoCall = true,
    this.liveTracking = true,
    this.recordEvidence = true,
    this.pin = '',
    this.duressPin = '',
  }) : contacts = contacts ?? <EmergencyContact>[];

  List<EmergencyContact> get validContacts => contacts.where((c) => c.isValid).toList();

  List<String> get phoneNumbers => validContacts.map((c) => c.phone.trim()).toList();

  EmergencyContact? get primaryContact => validContacts.isEmpty ? null : validContacts.first;

  String get displayName => userName.trim().isEmpty ? 'Fox-Hound user' : userName.trim();

  Map<String, dynamic> toJson() => {
        'onboarded': onboarded,
        'userName': userName,
        'contacts': contacts.map((c) => c.toJson()).toList(),
        'alertEmail': alertEmail,
        'motionDetection': motionDetection,
        'sensitivity': sensitivity.name,
        'voiceTrigger': voiceTrigger,
        'safeWord': safeWord,
        'silentListening': silentListening,
        'volumeButtonTrigger': volumeButtonTrigger,
        'powerButtonTrigger': powerButtonTrigger,
        'backgroundGuard': backgroundGuard,
        'safeWalkNotifyContacts': safeWalkNotifyContacts,
        'smsLanguage': smsLanguage.name,
        'lowBatteryAlert': lowBatteryAlert,
        'testMode': testMode,
        'countdownSeconds': countdownSeconds,
        'safeLabel': safeLabel,
        'unsafeLabel': unsafeLabel,
        'autoCall': autoCall,
        'liveTracking': liveTracking,
        'recordEvidence': recordEvidence,
        'pin': pin,
        'duressPin': duressPin,
      };

  factory AppSettings.fromJson(Map<String, dynamic> j) {
    final d = AppSettings();
    return AppSettings(
      onboarded: (j['onboarded'] as bool?) ?? d.onboarded,
      userName: (j['userName'] as String?) ?? d.userName,
      contacts: ((j['contacts'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => EmergencyContact.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
      alertEmail: (j['alertEmail'] as String?) ?? d.alertEmail,
      motionDetection: (j['motionDetection'] as bool?) ?? d.motionDetection,
      sensitivity: Sensitivity.values.firstWhere(
        (s) => s.name == j['sensitivity'],
        orElse: () => d.sensitivity,
      ),
      voiceTrigger: (j['voiceTrigger'] as bool?) ?? d.voiceTrigger,
      safeWord: (j['safeWord'] as String?) ?? d.safeWord,
      silentListening: (j['silentListening'] as bool?) ?? d.silentListening,
      volumeButtonTrigger: (j['volumeButtonTrigger'] as bool?) ?? d.volumeButtonTrigger,
      powerButtonTrigger: (j['powerButtonTrigger'] as bool?) ?? d.powerButtonTrigger,
      backgroundGuard: (j['backgroundGuard'] as bool?) ?? d.backgroundGuard,
      safeWalkNotifyContacts: (j['safeWalkNotifyContacts'] as bool?) ?? d.safeWalkNotifyContacts,
      smsLanguage: SmsLanguage.values.firstWhere(
        (l) => l.name == j['smsLanguage'],
        orElse: () => d.smsLanguage,
      ),
      lowBatteryAlert: (j['lowBatteryAlert'] as bool?) ?? d.lowBatteryAlert,
      testMode: (j['testMode'] as bool?) ?? d.testMode,
      countdownSeconds: (j['countdownSeconds'] as int?) ?? d.countdownSeconds,
      safeLabel: (j['safeLabel'] as String?) ?? d.safeLabel,
      unsafeLabel: (j['unsafeLabel'] as String?) ?? d.unsafeLabel,
      autoCall: (j['autoCall'] as bool?) ?? d.autoCall,
      liveTracking: (j['liveTracking'] as bool?) ?? d.liveTracking,
      recordEvidence: (j['recordEvidence'] as bool?) ?? d.recordEvidence,
      pin: (j['pin'] as String?) ?? d.pin,
      duressPin: (j['duressPin'] as String?) ?? d.duressPin,
    );
  }

  AppSettings copy() => AppSettings.fromJson(
        jsonDecode(jsonEncode(toJson())) as Map<String, dynamic>,
      );

  static Future<AppSettings> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null) return AppSettings();
      return AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (e) {
      debugPrint('Settings load failed: $e');
      return AppSettings();
    }
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(toJson()));
  }
}
