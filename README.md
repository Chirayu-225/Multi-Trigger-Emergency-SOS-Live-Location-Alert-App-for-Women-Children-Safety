# Fox-Hound — the safety app that works when you can't

Most SOS apps assume you can unlock your phone, open an app and press a button. In a real assault, fall or accident you often can't — and an attacker who sees a panic button will take the phone away.

**Fox-Hound detects distress on its own and alerts your trusted contacts with your live location, even if you never touch the screen.**

---

## How it works

```
 BEFORE   Safe Walk timer runs out without check-in ─► disguised check-in ─► SOS
 DURING   Fall / struggle ──► disguised 20 s check-in ──► no answer ──► SOS
          Secret codeword ───────────────────────────────────────────► SOS (instant)
          Power button x5 (phone locked) / Quick Settings tile / volume-down x3 / hold button ► SOS (instant)
 AFTER    SOS = GPS fix ─► SMS to all contacts ─► email ─► audio evidence ─► auto-call
                ─► nearest police station + hospital ─► live location every 2 min
                ─► "Mom has seen your alert" when a contact replies
```

## Features

| | Feature | What it does |
|---|---|---|
| 💥 | **Fall & struggle detection** | Accelerometer at 50 Hz. A fall = free-fall followed by a hard impact. A struggle = 3 separate violent spikes within 2 s. Low / Medium / High sensitivity. |
| 🗣️ | **Voice codeword** (Android) | Continuous on-device speech recognition for a word you choose (default `samosa`). Whole-word match, so similar words don't fire. "Silent listening" mutes the recognizer's beep. |
| ⏱️ | **Disguised check-in** | After a fall, a countdown with two harmless-looking buttons you name yourself (e.g. *Call Mom* = I'm safe, *Order Pizza* = send SOS now). An attacker can't tell which one cancels. +10 s up to 60 s. |
| 📍 | **Real GPS location** | Fresh fix (warmed up during the countdown), falls back to last-known position. Accuracy and battery % included in the message. |
| 💬 | **Automatic SMS to up to 5 contacts** | Silent on Android (no tap needed). iOS opens a pre-filled message. Plain-ASCII text so it fits in as few SMS segments as possible. |
| 📞 | **Auto-call** | Direct call to your first contact (Android). If unanswered it shows as a missed call; if answered, they can hear what is happening. No police call from the victim's phone by design: she often can't speak, so the SOS text tells contacts to call 112 with her live location. |
| 🛰️ | **Live tracking** | A new location SMS every 2 minutes for 30 minutes, until you mark yourself safe. |
| 🎙️ | **Audio evidence** | Records a 60 s clip to the phone the moment SOS fires. |
| 🔐 | **PIN + duress PIN** | The PIN is needed to stop an SOS or open settings. The **duress PIN** looks like it cancels the SOS, but tracking carries on in the background and contacts get a silent "NOT safe" warning. |
| 🚶 | **Safe Walk** | Set "Home in 20 min". Contacts get a start text; if you don't check in by then, the check-in countdown and SOS follow automatically. +10 min if running late; the duress PIN at check-in looks normal but starts a silent alert. |
| 🔘 | **Power button ×5** (Android) | Press power 5 times within 3 s — works with the phone **locked in a pocket** while background protection runs. |
| 🚓 | **Nearest police & hospital** | Right after the SOS, finds the closest police station and hospital from her GPS position (free OpenStreetMap data, no API key) and texts contacts their names, distance and map links, so they can tell 112 exactly which station is nearest. Shown on the SOS screen with one-tap directions. |
| 🔲 | **Quick Settings SOS tile** (Android) | An "SOS" tile in the pull-down shade, usable from the lock screen without opening the app. *Settings → Add SOS tile* adds it in one tap on Android 13+. |
| 💬 | **Contact acknowledgement** (Android) | When a contact replies to the SOS text, the SOS screen shows "Mom has seen your alert" with their message, and the reply is saved in the incident log. |
| 📢 | **Loud siren** (Android) | The opposite of stealth: full-volume siren on the alarm channel (plays even in silent mode), flashlight strobe and a flashing screen. Hold to stop. Can also send the SOS at the same time. |
| 🔋 | **Low-battery location text** (Android) | At 10% battery (not charging), contacts get her last known location once — if the phone dies, they still know where she was. |
| 🗣️ | **Alerts in Hindi / Kannada** | All alert texts available in English, हिन्दी or ಕನ್ನಡ. Links and place names stay in English. |
| 🧪 | **Test mode** | Triggers are logged, nothing is sent. *Drop test* gives a detection rate; *Daily use* gives false alarms per hour. Copy the log as CSV for your slides. |
| 🌑 | **Stealth screen** | Pure-black screen that looks like the phone is off. Hold anywhere 2 s for a silent SOS; double-tap to exit. |
| 📱 | **Fake incoming call** | Realistic ringing call from "Mom" after 5 s – 1 min: a polite way out of an uncomfortable situation. |
| 🌙 | **Background protection** (Android) | Foreground service + wake lock keep detection running with the screen off. A full-screen "Are you okay?" alert with an **I'M SAFE** button appears if distress is detected in the background. |
| 🗂️ | **Incident log** | Every alert (including cancelled false alarms) with time, trigger, location and what was sent. |
| ✅ | **"I'm safe" follow-up** | Contacts get an all-clear SMS when you stop the SOS. |
| 🧪 | **Test & demo tools** | Send a test SMS to your contacts, or simulate a fall without dropping your phone. |

## Tech stack

* **Flutter / Dart 3** — UI and all detection logic (`lib/`)
* **Kotlin platform channel** (`android/.../MainActivity.kt`, `GuardService.kt`) — SpeechRecognizer, SmsManager, direct calling, foreground service, notifications, volume-key trigger, ringtone, vibration
* `sensors_plus` (accelerometer), `geolocator` (GPS), `record` (audio evidence), `shared_preferences` (settings + incident log), `permission_handler`, `url_launcher`, `http` (EmailJS)

```
lib/
  main.dart                 app entry + screen switcher
  config.dart               constants, EmailJS keys
  theme.dart                palette + shared widgets
  models/                   AppSettings, Incident
  services/
    sos_controller.dart     state machine: idle → countdown → sos → safe
    distress_detector.dart  fall / struggle algorithm (unit-tested)
    alert_service.dart      SMS, call, email, message text
    location_service.dart   GPS with fallbacks
    evidence_recorder.dart  audio clip
    native_bridge.dart      MethodChannel to Kotlin
  screens/                  home, countdown, sos, safe, settings, stealth, fake call, history
test/widget_test.dart       detector, message and settings tests + first-launch widget test
```

## Run it

Requirements: Flutter 3.41+ (Dart 3.11+), a **physical phone** (emulators don't give real sensor, SMS or call behaviour).

```bash
flutter pub get
flutter test          # unit + widget tests
flutter run           # on a connected phone
flutter build apk --release
```

On first launch, enter your name and at least one emergency contact, then grant the permissions (microphone, phone, SMS, location, notifications).

### Optional: email alerts
Email uses [EmailJS](https://www.emailjs.com/). Use your own keys:

```bash
flutter run --dart-define=EMAILJS_SERVICE_ID=xxx --dart-define=EMAILJS_TEMPLATE_ID=xxx --dart-define=EMAILJS_PUBLIC_KEY=xxx
```
In the EmailJS dashboard enable **Account → Security → Allow EmailJS API for non-browser applications**. Template variables available: `to_email`, `user_name`, `location_url`, `message`, `time`.

### iOS notes
iOS works in the foreground: motion detection, GPS, SMS composer, call, evidence recording, stealth screen, fake call, PIN. The duress PIN only closes the SOS screen on iOS: it sends no alert. Apple doesn't allow silent SMS, always-on speech recognition or volume-button capture, so those are Android-only.

## Known limitations (honest list)
* **The incident log opens without a PIN and shows that a duress code was used.** Anyone who holds the unlocked phone can open it from the home screen and read "Duress code used".
* **On iOS, the duress PIN sends no alert message and starts no new tracking.** It only closes the SOS screen. The silent "NOT safe" message and the live tracking work on Android only.
* Background detection stops if the user swipes the app away from Recents (Android ties the Dart engine to the activity).
* Some phones (Xiaomi, Oppo, Vivo, Samsung) aggressively kill background apps — users should set Fox-Hound's battery mode to *Unrestricted*.
* Google's speech recognizer may stop serving a background app on some devices; the voice codeword is most reliable with the app open.
* On Android 10+, the call audio and the evidence recorder can't both use the mic; the recording may be silent while the call is active.
* Many phones have their own *Emergency SOS* on 5 power presses (Pixel, some Samsung/OnePlus). Turn that off on the demo phone, or both will fire.
* On iOS, the Safe Walk timer only fires when the app is reopened (iOS suspends background timers).
* `SEND_SMS` / `RECEIVE_SMS` / `CALL_PHONE` are restricted permissions on Google Play and need a policy declaration (fine for sideloaded APKs).

## Roadmap
Smartwatch / BLE panic button · cloud backup of evidence · nearby-volunteer network · safe-route heat map from incident data · on-device ML model for scream detection.
