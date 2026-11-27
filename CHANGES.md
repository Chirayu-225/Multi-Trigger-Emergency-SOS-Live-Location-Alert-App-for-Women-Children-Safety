# Changes in v1.4.1 (pre-demo hardening)

## Bugs fixed
| # | Problem | Impact | Fix |
|---|---|---|---|
| 1 | Cancelling an SOS (PIN) while it was still waiting for GPS (up to 6 s) | The SOS text still went out *after* "I'm safe", and 30 min of live tracking started with no screen to stop it | `fireSos` checks after every await that this SOS is still active; "I'm safe" is only sent if the SOS text was actually sent (`sos_controller.dart`) |
| 2 | Back on the home screen finished the Android activity | `MainActivity.onDestroy` stopped background protection: power x5, tile and motion detection silently died | Back now moves the app to the background (`main.dart`, `moveToBackground` in `MainActivity.kt`) |
| 3 | Auto-call used `ACTION_CALL` via `startActivity` | Blocked on Android 10+ when the phone is locked / app in background (power x5, tile, Safe Walk expiry) | `TelecomManager.placeCall` first, intent as fallback |
| 4 | Silent SMS used the default SmsManager only | On dual-SIM phones set to "Ask every time" SMS could fail silently | Picks the default SMS SIM, else the first active SIM (`READ_PHONE_STATE` added) |
| 5 | If silent SMS failed, every message fell back to the Messages composer | Duress alert / live updates / low-battery text could pop up a visible Messages window in front of an attacker | `allowComposer: false` for all silent/background messages |
| 6 | Silent duress alert (Safe Walk check-in) only tracked if "Live tracking" was on | The duress text promises "Live updates continue" | Duress always starts live tracking |
| 7 | Shaking the phone while the siren plays | Motion detector opened the check-in countdown, which closed the siren | Motion triggers are ignored while the siren screen is open |

---

# Changes in v1.4.0

## New features
| Feature | Where | Notes |
|---|---|---|
| **Loud siren + torch strobe** | `screens/siren_screen.dart`, `MainActivity.kt` (`startSiren`/`stopSiren`) | Synthesised 700-1600 Hz sweep on the alarm stream at max volume (restored afterwards), torch strobe, flashing screen (~2 Hz, below photosensitivity limits). Hold 1.5 s to stop. "Also send SOS" runs the SOS underneath without closing the siren. Home tile + "Sound loud siren" button on the SOS screen. iOS: flashing screen only. |
| **Low-battery location text** | `sos_controller.dart` (`_checkBattery`), `MainActivity.kt` (`isCharging`) | Checks every 2 min while the app/background protection runs. At <=10% and not charging, sends the last location once; re-arms after charging or going above 20%. Toggle in Settings. |
| **Hindi / Kannada alert texts** | `services/alert_messages.dart`, Settings | Every alert type translated. Unicode SMS is ~3-4 segments per alert vs ~2 in English. **Have a native speaker proof-read before the event.** |
| **Test mode + stats** | `models/test_log.dart`, `screens/test_mode_screen.dart` | While ON, every trigger (fall, struggle, voice, power, tile, volume, hold, Safe Walk expiry) is logged with a vibration instead of acting. Drop-test detection rate, daily false alarms/hour, CSV copy. Amber banner on the home screen so it's never left on by accident. |

Home grid now has 6 tiles (added Loud siren and Test mode). No other behaviour changed. Feature 9 (cab number-plate capture) is on hold.

---

# Changes in v1.3.0

## New features
| Feature | Where | Notes |
|---|---|---|
| **Nearest police station & hospital** | `services/places_service.dart`, `sos_controller.dart`, `sos_screen.dart` | OpenStreetMap Overpass lookup within 5 km. Runs in parallel (pre-fetched during the countdown) so it never delays the SOS; contacts get a follow-up SMS: *"Police: Jayanagar Police Station, 650 m away <map link>. Hospital: ..."*. English/ASCII names only so the SMS stays short. SOS screen shows directions buttons. Needs mobile data; if the lookup fails the SOS is unaffected. |
| **Quick Settings SOS tile** | `SosTileService.kt`, `MainActivity.kt`, manifest | Tap = instant SOS, works from the lock screen. If the app isn't running, the tile opens it and the SOS fires on launch. *Settings → Permissions & shortcuts → Add SOS tile* (Android 13+ one-tap; older phones: edit Quick Settings and drag it in). |

No existing behaviour changed. New unit tests for the place lookup (closest pick, ASCII-only names, distance).

---

# Changes in v1.2.0

## New features
| Feature | Where | Notes |
|---|---|---|
| **Power button ×5 SOS** | `GuardService.kt` (screen on/off receiver), `sos_controller.dart` | 5 screen toggles within 3 s → SOS. Works with the phone locked while background protection runs. Toggle in Settings. |
| **Safe Walk** | `screens/safe_walk_screen.dart`, `sos_controller.dart` | Timed journey with destination; start/arrival texts (toggle); vibration warning 2 min before; expiry → disguised countdown → SOS; +10 min; PIN/duress PIN at check-in; live card on home screen. |
| **Contact acknowledgement** | `MainActivity.kt` (SMS_RECEIVED receiver), `sos_screen.dart` | While an SOS is active, replies from saved contacts appear on the SOS screen ("Mom has seen your alert") with vibration, and are stored in the incident log. Other senders are ignored. |

Also: new `RECEIVE_SMS` permission (same SMS permission prompt), silent duress alert reusable outside the SOS screen, an SOS now ends any running Safe Walk, new unit tests.

**Removed:** the "Call police (112)" button on the SOS screen. The victim usually can't speak, so the SOS text now tells contacts directly: "Call 112 now and give police this location."

**Did this change any existing behaviour?** No. The home grid now shows Safe Walk instead of the duplicate Settings tile (Settings stays on the top-right icon).

## Demo additions
* **Before:** start a Safe Walk with the **1 min** chip. The teammate shows the "started a Safe Walk" text; a minute later the check-in countdown appears on its own.
* **During:** lock the phone, press power 5 times → teammate's phone buzzes with the SOS.
* **After:** teammate replies "Coming" → the SOS screen flips to "has seen your alert".

---

# Changes in v1.1.0

## Bugs fixed

| # | Problem in the original build | Impact | Fix |
|---|---|---|---|
| 1 | UI said scream **"SAMOSA"**, Kotlin listened for **"recon"**, code comment said **"help"** | Voice SOS never fired during a demo | Codeword is a single setting passed from Dart to Kotlin; whole-phrase matching |
| 2 | No `<queries>` entry for `android.speech.RecognitionService` | On Android 11+ `isRecognitionAvailable()` returns false, so voice trigger silently never started | Added to the manifest |
| 3 | `INTERNET` permission only in debug/profile manifests | Email alerts fail in **release** APKs | Added to main manifest |
| 4 | Used `userAccelerometerEventStream` (gravity removed) but free-fall logic expected ~9.8 m/s² at rest | Phone at rest looked like permanent free fall; "fall detection" was really any single bump | Switched to gravity-inclusive accelerometer; rewrote algorithm with unit tests |
| 5 | Sampling at 80 ms (12.5 Hz) | Short impact spikes (10–50 ms) were missed | 20 ms (50 Hz) with spike de-duplication |
| 6 | Location was a hard-coded Bengaluru coordinate | "Location shared" was fake – judges would catch this | Real GPS via `geolocator`, prefetched during the countdown |
| 7 | SOS screen always showed ✓ for call, email, location, contacts | Misleading status | Live per-step status (running / done / failed / skipped) |
| 8 | Name, phone, email and city hard-coded in `main.dart` (a teammate's real number & email) | Privacy leak in a public repo; app unusable by anyone else | Setup screen; data stored on device |
| 9 | Only one contact, email-only alert | Email is slow; many contacts don't check it | SMS to up to 5 contacts + optional email |
| 10 | `test/widget_test.dart` referenced `MyCounterApp` (doesn't exist) | `flutter test` / `flutter analyze` fail | New tests for detector, messages, settings and first launch |
| 11 | No iOS permission strings | iOS app crashes when mic/location is requested | Added `NS*UsageDescription` keys and URL schemes |
| 12 | Timer ring used `/ 20` constant and `SweepGradient` with zero sweep | Wrong ring after extending time; assertion error at 0 s | Fraction based on actual total; guarded sweep |
| 13 | Labels shipped as "Ligma" / "Code Hazard"; "Rate this app" did nothing | Unprofessional in front of judges | Sensible defaults; dead button removed |
| 14 | README promised noise-meter scream detection and a blacked-out stealth UI that weren't in the code | Credibility risk | README rewritten to match the app; stealth screen actually built |
| 15 | `noise_meter`, `flutter_phone_direct_caller` unused/replaced; `shared_preferences` declared but unused | Bloat, build risk | Removed / now used |
| 16 | Package `com.example.coolapp`, label "coolapp" | Can't be published; looks unfinished | `com.foxhound.safety`, label "Fox-Hound" |
| 17 | Gradle `android/build/` reports committed | Repo noise | Removed |

## New features
Fall/struggle sensitivity · SOS hold button · volume-down ×3 trigger · stealth screen with silent SOS · live location SMS every 2 min · audio evidence · auto-call + police button · PIN and duress PIN · "I'm safe" follow-up SMS · background protection service with full-screen "Are you okay?" alert · fake incoming call · incident log · test SMS and simulate-fall demo tools · first-run setup.

## Before you demo — checklist
1. `flutter pub get && flutter test && flutter run --release` on a real Android phone with a SIM.
2. Add a teammate as contact #1; tap **Settings → Send test SMS** to confirm SMS works on that SIM.
3. Set Battery → *Unrestricted* for Fox-Hound (MIUI/ColorOS/OneUI) so background mode survives.
4. Say the codeword once with the app open to confirm the recognizer hears it in the venue's noise.
5. Turn **Auto-call** off for the stage demo if you don't want a phone ringing mid-pitch (or keep it on — it's a strong moment).
