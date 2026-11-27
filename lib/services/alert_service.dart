import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../models/app_settings.dart';
import 'alert_messages.dart';
import 'places_service.dart';
import 'native_bridge.dart';

export 'alert_messages.dart' show AlertKind;

/// Builds and delivers alert messages (SMS, call, email).
///
/// English messages are plain ASCII on purpose: a single emoji or non-Latin
/// character switches SMS to UCS-2, cutting a segment from 160 to 70 chars.
class AlertService {
  AlertService._();

  /// Language for all outgoing alert texts. Set from [AppSettings.smsLanguage].
  static SmsLanguage language = SmsLanguage.english;

  static String buildMessage({
    required AlertKind kind,
    required String name,
    String? reason,
    String? mapsLink,
    double? accuracyMeters,
    int? battery,
    int? updateNumber,
    DateTime? at,
    String? destination,
    DateTime? eta,
    NearbyHelp? nearby,
    SmsLanguage? lang,
  }) {
    return AlertMessages.render(
      kind,
      lang ?? language,
      MessageData(
        name: name,
        time: _formatTime(at ?? DateTime.now()),
        reason: reason,
        mapsLink: mapsLink,
        accuracyMeters: accuracyMeters,
        battery: battery,
        updateNumber: updateNumber,
        destination: destination,
        eta: eta == null ? null : _formatTime(eta),
        nearby: nearby,
      ),
    );
  }

  static String _formatTime(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)} ${two(t.day)}/${two(t.month)}/${t.year}';
  }

  /// Android: silent SMS via SmsManager (no user interaction needed).
  /// iOS: opens the Messages composer pre-filled (Apple does not allow silent SMS).
  /// Returns the number of recipients the message was dispatched to.
  ///
  /// [allowComposer] = false for silent/background messages (duress, live
  /// updates, low battery, nearby help): if silent sending fails on Android we
  /// must not pop up a visible Messages window instead.
  static Future<int> sendSms(List<String> numbers, String message, {bool allowComposer = true}) async {
    if (numbers.isEmpty) return 0;
    if (NativeBridge.isAndroid) {
      final sent = await NativeBridge.sendSms(numbers, message);
      if (sent > 0 || !allowComposer) return sent;
      // No SMS permission / no SIM: fall back to the composer.
    }
    final body = Uri.encodeComponent(message);
    final Uri uri = NativeBridge.isIOS
        ? Uri.parse('sms:/open?addresses=${numbers.join(',')}&body=$body')
        : Uri.parse('sms:${numbers.join(',')}?body=$body');
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      return ok ? numbers.length : 0;
    } catch (e) {
      debugPrint('SMS composer failed: $e');
      return 0;
    }
  }

  /// Android: direct call (CALL_PHONE). iOS: system call prompt.
  static Future<bool> call(String number) async {
    if (number.trim().isEmpty) return false;
    if (NativeBridge.isAndroid) {
      if (await NativeBridge.placeCall(number)) return true;
    }
    try {
      return await launchUrl(Uri(scheme: 'tel', path: number.trim()),
          mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('Call failed: $e');
      return false;
    }
  }

  /// Optional email via EmailJS. Returns false when not configured or on failure.
  static Future<bool> sendEmail({
    required String toEmail,
    required String userName,
    required String message,
    String? mapsLink,
  }) async {
    if (toEmail.trim().isEmpty || AppConfig.emailJsPublicKey.isEmpty) return false;
    try {
      final response = await http
          .post(
            Uri.parse('https://api.emailjs.com/api/v1.0/email/send'),
            // 'origin' kept from the original build; EmailJS also needs
            // "Allow EmailJS API for non-browser applications" enabled.
            headers: {'Content-Type': 'application/json', 'origin': 'http://localhost'},
            body: jsonEncode({
              'service_id': AppConfig.emailJsServiceId,
              'template_id': AppConfig.emailJsTemplateId,
              'user_id': AppConfig.emailJsPublicKey,
              'template_params': {
                'to_email': toEmail.trim(),
                'user_name': userName,
                'user_city': '',
                'location_url': mapsLink ?? 'Location unavailable',
                'message': message,
                'time': DateTime.now().toLocal().toString(),
              },
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) {
        debugPrint('EmailJS ${response.statusCode}: ${response.body}');
      }
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('Email failed: $e');
      return false;
    }
  }
}
