import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Thin wrapper over the Android MethodChannel implemented in MainActivity.kt.
/// Every call is a safe no-op on iOS/other platforms (returns null/false).
class NativeBridge {
  NativeBridge._();

  // Must match MainActivity.CHANNEL exactly.
  static const MethodChannel _channel = MethodChannel('com.foxhound.safety/native');

  static bool get isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static bool get isIOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// Receives native events: wakeTriggered, wakeStatus, wakeError,
  /// volumeTrigger, powerTrigger, tileTrigger, smsReceived (JSON), notificationAction.
  static void setEventHandler(void Function(String event, String? data) handler) {
    if (!isAndroid) return;
    _channel.setMethodCallHandler((call) async {
      handler(call.method, call.arguments?.toString());
      return null;
    });
  }

  static Future<T?> _invoke<T>(String method, [Map<String, dynamic>? args]) async {
    if (!isAndroid) return null;
    try {
      return await _channel.invokeMethod<T>(method, args);
    } catch (e) {
      debugPrint('NativeBridge.$method failed: $e');
      return null;
    }
  }

  // ── Voice trigger
  static Future<bool> isSpeechAvailable() async =>
      (await _invoke<bool>('isSpeechAvailable')) ?? false;

  static Future<void> startListening({required String phrase, required bool silent}) async {
    await _invoke<bool>('startListening', {'phrase': phrase, 'silent': silent});
  }

  static Future<void> stopListening() async {
    await _invoke<bool>('stopListening');
  }

  // ── Alerts
  /// Sends silently via SmsManager. Returns how many numbers the SMS was dispatched to.
  static Future<int> sendSms(List<String> numbers, String message) async =>
      (await _invoke<int>('sendSms', {'numbers': numbers, 'message': message})) ?? 0;

  static Future<bool> placeCall(String number) async =>
      (await _invoke<bool>('placeCall', {'number': number})) ?? false;

  // ── Background protection
  /// Returns true if the foreground service was started.
  static Future<bool> startGuard() async => (await _invoke<bool>('startGuard')) ?? false;

  static Future<void> stopGuard() async {
    await _invoke<bool>('stopGuard');
  }

  static Future<void> showDistressAlert(int seconds) async {
    await _invoke<bool>('showDistressAlert', {'seconds': seconds});
  }

  static Future<void> cancelDistressAlert() async {
    await _invoke<bool>('cancelDistressAlert');
  }

  static Future<void> setVolumeTrigger(bool enabled) async {
    await _invoke<bool>('setVolumeTrigger', {'enabled': enabled});
  }

  /// Power button pressed 5 times quickly (works with the screen locked while
  /// background protection is running).
  static Future<void> setPowerTrigger(bool enabled) async {
    await _invoke<bool>('setPowerTrigger', {'enabled': enabled});
  }

  /// Starts forwarding incoming SMS to Dart (for contact acknowledgements).
  static Future<bool> startSmsListening() async =>
      (await _invoke<bool>('startSmsListening')) ?? false;

  static Future<void> stopSmsListening() async {
    await _invoke<bool>('stopSmsListening');
  }

  // ── Quick Settings tile
  /// Action the app was launched with (e.g. 'sos' from the tile), consumed once.
  static Future<String?> takeLaunchAction() => _invoke<String>('takeLaunchAction');

  /// Android 13+: asks the system to add the SOS tile to Quick Settings.
  /// Returns true if it was added or is already there.
  static Future<bool> requestAddTile() async => (await _invoke<bool>('requestAddTile')) ?? false;

  // ── Siren
  /// Loud synthesised siren on the alarm stream (max volume, plays in silent
  /// mode) plus optional torch strobe.
  static Future<void> startSiren({bool strobe = true}) async {
    await _invoke<bool>('startSiren', {'strobe': strobe});
  }

  static Future<void> stopSiren() async {
    await _invoke<bool>('stopSiren');
  }

  // ── Misc
  /// Moves the app to the background without finishing the activity, so the
  /// Flutter engine and background protection keep running (used for Back).
  static Future<void> moveToBackground() async {
    if (!isAndroid) {
      await SystemNavigator.pop();
      return;
    }
    final ok = await _invoke<bool>('moveToBackground');
    if (ok != true) await SystemNavigator.pop();
  }

  static Future<int?> batteryLevel() => _invoke<int>('batteryLevel');

  static Future<bool> isCharging() async => (await _invoke<bool>('isCharging')) ?? false;

  static Future<void> startRingtone() async {
    await _invoke<bool>('startRingtone');
  }

  static Future<void> stopRingtone() async {
    await _invoke<bool>('stopRingtone');
  }

  static Future<void> vibrate(List<int> pattern) async {
    if (!isAndroid) {
      await HapticFeedback.heavyImpact();
      return;
    }
    await _invoke<bool>('vibrate', {'pattern': pattern});
  }
}
