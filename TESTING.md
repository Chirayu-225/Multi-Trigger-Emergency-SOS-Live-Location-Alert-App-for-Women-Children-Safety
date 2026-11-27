# Fox-Hound — device test plan (v1.4)

Run on a real Android phone with a SIM and mobile data.

```bash
flutter pub get
flutter analyze        # must show no errors
flutter test           # unit + widget tests
flutter run --release
```

## 0. Before testing
- [ ] Phone's own **Emergency SOS** gesture is OFF (Settings → Safety & emergency). Otherwise power presses may call 112.
- [ ] Contact #1 is a teammate who knows you're testing.
- [ ] Settings → **Auto-call OFF** while testing (turn back on for the final run).
- [ ] Home shows **BACKGROUND ON**. If not: Settings → Permissions & shortcuts → Grant permissions.
- [ ] After any SOS: tap **I'm safe now** to reset (teammate gets an "I'm safe" text).

Debug log while testing: `adb logcat | findstr /i "FoxHound flutter"` (Windows) or `| grep -iE "FoxHound|flutter"`.

## 1. Power button ×5
- [ ] Lock phone → press power 5× within 3 s → vibration, teammate gets SOS, SOS screen reason "Power-button SOS (phone locked)".
- [ ] Same with the app in the background.

## 2. Safe Walk
- [ ] **1 min** walk → teammate gets "started a Safe Walk" → after 1 min the check-in countdown appears → let it run out → SOS "Safe Walk to Home - no check-in".
- [ ] Repeat, tap the "I am safe" label at the countdown → "You are safe", nothing sent.
- [ ] 10 min walk → **I've arrived** → teammate gets "reached Home safely".
- [ ] Home-screen card shows time left; **+10 min** adds time.
- [ ] With PIN 1234 / duress 9999: check in with **9999** → looks normal, teammate gets "SILENT ALERT" + live updates. Stop via Settings → Test & demo → Stop silent tracking.

## 3. Contact acknowledgement
- [ ] Trigger SOS → "Waiting for a contact to reply…".
- [ ] Teammate replies by **SMS** (not WhatsApp) → green card "<name> has seen your alert" + vibration.
- [ ] Incident log shows the reply. SMS from an unknown number is ignored.

## 4. Nearest police station & hospital
- [ ] With mobile data: SOS → step "Nearest police & hospital" turns green within ~10 s; teammate gets a 2nd text with names, distances, links; SOS screen shows Police/Hospital direction buttons.
- [ ] Open the links — are they real places near you?
- [ ] No internet (airplane mode, Wi-Fi off): main SOS still goes out; this step says "Could not look up nearby places".

## 5. Quick Settings tile
- [ ] Settings → Permissions & shortcuts → **Add SOS tile** (or drag it in via the Quick Settings edit/pencil icon).
- [ ] App open → tap tile → SOS; tile shows "SOS sent".
- [ ] Locked phone → pull down → tap tile → SOS without unlocking.
- [ ] Force-stop the app → tap tile → app opens and SOS fires.

## 6. Loud siren
- [ ] Home → **Loud siren** → very loud siren (even with phone on silent), flashlight strobes, screen flashes red/white.
- [ ] Back button does NOT stop it; **Hold to stop** (1.5 s) stops sound + torch, and the alarm volume returns to what it was.
- [ ] Tap **Also send SOS** → siren keeps going, teammate gets SOS. Stop siren → SOS screen is underneath.
- [ ] From an active SOS screen → **Sound loud siren** works.
- ⚠️ Test in an open space; it is genuinely loud.

## 7. Low-battery text
- [ ] Settings → Low-battery location text ON.
- [ ] Let the phone drain to ≤10% **unplugged** (or test on a phone that's already low) with the app/background running → within ~2 min teammate gets "phone battery is at X%. Last known location…".
- [ ] It's sent only once; plug in → charge above 20% → it re-arms.

## 8. Test mode (use this to get numbers for the pitch)
- [ ] Home → **Test mode** → switch ON → amber "TEST MODE" banner on the home screen.
- [ ] Any trigger (hold SOS, power ×5, voice, tile) → only a short vibration + a log entry. **Teammate must receive nothing.**
- [ ] **Drop test**: drop the phone onto a bed/sofa ~1 m, tap **+1 drop** each time, 20-30 drops → note the detection rate.
- [ ] **Daily use**: start a new session, carry the phone normally 1-2 h (walk, stairs, bus) → note false alarms per hour.
- [ ] **Copy CSV** → paste into Google Sheets for the slide.
- [ ] Don't use "Simulate fall" during a drop test (it counts as a fall).
- [ ] **Switch Test mode OFF before the demo.**

## 9. Alert language
- [ ] Settings → Alert text language → हिन्दी → Save → Test & demo → **Send test SMS** → teammate gets Hindi text.
- [ ] Same for ಕನ್ನಡ. Trigger one SOS in each language and check the text reads naturally (ask a native speaker).
- [ ] Switch back to the language you'll demo in.

## 10. Regression (old features still work)
- [ ] Voice codeword → instant SOS.
- [ ] Simulate fall → disguised countdown → timeout → SOS with real GPS link.
- [ ] Volume-down ×3 (app open) → SOS.
- [ ] Stealth screen: hold 2 s → silent SOS; double-tap exits.
- [ ] Fake call rings and can be answered.
- [ ] Incident log shows everything above.

## 11. v1.4.1 regression checks
- [ ] Home screen → press **Back** → app goes to background, "Protection active" notification stays → lock phone → power x5 → SOS fires.
- [ ] Set a PIN. Turn on airplane mode + Wi-Fi off (slow/no GPS), hold SOS, immediately tap **I'm safe now** and enter the PIN within ~3 s → teammate gets **nothing** (no SOS, no "I'm safe"); incident log says "Cancelled before the alert was sent".
- [ ] Auto-call ON, lock phone, power x5 → the call to contact #1 starts while locked.
- [ ] Dual-SIM phone with SMS set to "Ask every time" → Send test SMS → arrives without any prompt.
- [ ] Open Loud siren and shake the phone hard → siren keeps going (no check-in screen).

Report failures as: test number, what happened, what you expected, and the logcat lines around it.
