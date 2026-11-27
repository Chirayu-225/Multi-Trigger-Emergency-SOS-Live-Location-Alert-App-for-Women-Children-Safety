/// App-wide constants. User-specific data (name, contacts, email, safe word)
/// lives in [AppSettings] and is entered on the in-app setup screen, not here.
class AppConfig {
  AppConfig._();

  static const String appName = 'Fox-Hound';

  // ── EmailJS (optional email alerts).
  // Override at build time, e.g.:
  //   flutter run --dart-define=EMAILJS_SERVICE_ID=... --dart-define=EMAILJS_TEMPLATE_ID=... --dart-define=EMAILJS_PUBLIC_KEY=...
  // In the EmailJS dashboard, enable "Allow EmailJS API for non-browser
  // applications" (Account → Security), otherwise requests from the app are rejected.
  static const String emailJsServiceId =
      String.fromEnvironment('EMAILJS_SERVICE_ID', defaultValue: 'service_5g2k1o4');
  static const String emailJsTemplateId =
      String.fromEnvironment('EMAILJS_TEMPLATE_ID', defaultValue: 'template_3qrw9eh');
  static const String emailJsPublicKey =
      String.fromEnvironment('EMAILJS_PUBLIC_KEY', defaultValue: '7nl4fncQpJdODJZaR');

  // ── SOS behaviour
  static const Duration liveUpdateInterval = Duration(minutes: 2);
  static const int maxLiveUpdates = 15; // 30 minutes of tracking
  static const Duration evidenceDuration = Duration(seconds: 60);
  static const Duration locationTimeout = Duration(seconds: 6);
  static const int maxContacts = 5;
  static const int maxCountdownSeconds = 60;
}
