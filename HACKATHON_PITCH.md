# Fox-Hound — Pitch & Demo Kit

## One-liner
**"Every safety app has a panic button. Fox-Hound is built for the moment you can't press it."**

## The problem (30 s)
* India registered **~4.4 lakh crimes against women in 2024** (NCRB, *Crime in India 2024*) — roughly **50 every hour**.
* Existing SOS apps need you to unlock the phone, open the app and press a button. In an assault, fall or accident you often can't — and an attacker who sees "SOS" on your screen takes the phone.
* Even when an alert goes out, it's usually a single static pin. Contacts don't know where you are 10 minutes later.

## Our solution (45 s)
Fox-Hound covers the whole journey — **before, during and after** danger:

* **Before:** *Safe Walk* — "Home in 20 min". Miss the check-in and the alert starts by itself.
* **During:** it **detects distress on its own** — and works even with the phone locked in a pocket (power button ×5).
* **After:** contacts get live location **plus the nearest police station and hospital**, and the moment one replies she sees **"Mom has seen your alert"**.

How it acts:

1. **Hands-free triggers** — fall and struggle detection from the accelerometer, a secret voice codeword, power button ×5 on a locked phone, volume-down ×3, a missed Safe Walk check-in, or a 2-second hold on a black "phone-off" screen.
2. **Disguised check-in** — before sending, it asks you with two harmless buttons ("Call Mom" / "Order Pizza"). Only you know which cancels. No answer in 20 s → SOS.
3. **SOS pipeline** — real GPS → silent SMS to up to 5 contacts → email → audio evidence → auto-call → live location every 2 minutes.
4. **Duress PIN** — if someone forces you to cancel, the duress PIN *looks* like it stops the alert while tracking quietly continues and contacts are told you are NOT safe.

## What makes it different (say this explicitly)
| Typical SOS app | Fox-Hound |
|---|---|
| Needs a button press | Fall, struggle and voice triggers |
| Obvious SOS screen | Stealth screen + decoy labels |
| One static location | Live updates every 2 min |
| Attacker can cancel it | Duress PIN keeps it running silently |
| Alert goes into the void | She sees when a contact has read it and replied |
| Family gets a pin, then must figure out which police station | Text includes the nearest station and hospital, with map links |
| Only reacts after an attack | Safe Walk notices when she *doesn't arrive* |
| Internet / app needed by contacts | Plain SMS — works on any phone |

## Live demo script (3 min) — rehearse this exactly

> Setup before going on stage: app open on home screen, teammate's phone is contact #1 and is on the table/visible to judges, phone volume up.

1. **Home screen (15 s)** — "Protection is on: motion, voice and background mode are all green. My teammate is my emergency contact."
2. **Fall → disguised check-in (40 s)** — Drop the phone onto a cushion from ~1 m (or *Settings → Simulate fall* if the venue is risky). The countdown appears. "An attacker sees a reminder with 'Call Mom' and 'Order Pizza'. Only I know Order Pizza means *send help now*." Tap **Order Pizza**.
3. **SOS pipeline (40 s)** — Point at the live checklist turning green: GPS, SMS, recording, call. Teammate holds up their phone: SMS with a Google Maps link. "No internet needed on their side — it's a plain SMS."
4. **Duress PIN (30 s)** — Tap *I'm safe now*, enter the **duress PIN**. Screen goes back to normal. "If someone forces me to cancel, this is what they see. But..." teammate reads out the *SILENT ALERT* SMS.
5. **Locked phone + acknowledgement (40 s)** — Lock the phone, put it in a pocket, press power 5 times. Teammate's phone buzzes with the SOS; teammate replies "Coming". Unlock: the SOS screen now says **"<name> has seen your alert"**. *(This replaces the voice demo if time is short; voice is the fallback.)*
6. **Safe Walk (20 s, optional)** — Start one with the 1-min chip at the beginning of the pitch; it expires on its own near the end and the check-in appears without anyone touching the phone. Strong closing moment.
7. **Stealth + fake call (30 s, optional)** — Open stealth screen: "Looks switched off. Hold 2 seconds anywhere — silent SOS." Then schedule a 5-second fake call: "and an exit before things escalate."

**Backup plan:** record a screen capture of the full demo the night before. If Wi-Fi/SIM/speech recognition fails on stage, switch to the video without apologising.

## Tech slide (20 s)
Flutter + Dart for UI and the detection state machine · Kotlin platform channel for SpeechRecognizer, SmsManager, direct calls, a foreground service and full-screen alerts · 50 Hz accelerometer with a free-fall + impact model and spike de-duplication (unit tested) · geolocator, record, shared_preferences.

## Business / impact (20 s)
* **Users:** women commuting late, students, solo travellers, elderly people living alone (falls).
* **Model:** free core app; B2B tier for colleges, BPOs and ride-hailing fleets (dashboard of incidents, campus security integration); later, wearable panic button.
* **Integration path:** India's ERSS 112 for direct dispatch.

## Judge Q&A — prepared answers

**Q: Won't it fire every time I drop my phone?**
That's what the check-in is for. A drop starts a 20 s countdown that you cancel with one tap, and every cancelled alert is logged, so we can tune sensitivity from real data. A fall needs a free-fall phase *and* an impact; a struggle needs three separate violent spikes in 2 s. Users can pick Low/Medium/High.

**Q: Does it work when the phone is locked / in a pocket?**
On Android, yes: a foreground service with a wake lock keeps motion detection running with the screen off, and a full-screen "Are you okay?" alert pops up with an I'M SAFE button. Voice is most reliable with the app open. iOS restricts background sensors and SMS, so iOS runs in the foreground.

**Q: Doesn't the phone's own Emergency SOS do power-button presses?**
Some phones have it, but it only calls 112 and shares a static location. Ours adds the disguised check-in, live tracking, evidence, the duress PIN and the acknowledgement loop. On the demo phone we turn the built-in gesture off so they don't both fire.

**Q: How accurate is the fall detection?**
*(Fill in from Test mode before the event)* "In our drop test it caught __ of __ real drops (__%), and in __ hours of normal carrying it raised __ false check-ins - each of which is cancelled with one tap before anything is sent."

**Q: What if she's somewhere crowded and wants attention, not stealth?**
Loud mode: a full-volume siren that plays even on silent, plus a flashlight strobe - and it can send the SOS at the same time.

**Q: Where does the police-station data come from?**
OpenStreetMap, the free open map (no API key, no cost). The lookup runs in parallel and never delays the SOS text; if there's no data connection the SOS still goes out and only the "nearest help" follow-up is skipped.

**Q: What if there's no internet?**
Alerts are SMS — they only need mobile signal. Email is optional extra.

**Q: Battery drain?**
The accelerometer at 50 Hz is cheap (it's what step counters use). Continuous speech recognition is the expensive part, so it's a toggle. Background mode is opt-in.

**Q: Privacy?**
Everything stays on the device: contacts, history, audio. Location is only sent during an SOS, only to contacts you chose.

**Q: Why doesn't the app call the police directly?**
In an attack she usually can't talk, and a 112 call needs someone to explain what is happening and where. Her contacts get the GPS link, battery, time and trigger, so they can brief the police far better. The SOS text tells them to call 112 immediately, and live updates keep them informed. Next step on our roadmap: escalate to 112 automatically if no contact replies within a few minutes.

**Q: Why not just use the 112 India app / Google Personal Safety?**
Those still need you to act. Our core is *automatic* detection plus deception (decoy labels, stealth screen, duress PIN) — designed for when the attacker is right there.

**Q: Can this go on the Play Store?**
SEND_SMS and CALL_PHONE are restricted permissions; safety apps can apply for an exception. Until then the app can fall back to the SMS composer.

**Q: What's next?**
Wearable/BLE panic button, an on-device ML model for screams, cloud backup of evidence, and a nearby-volunteer network.

## Common mistakes to avoid on stage
* Don't claim features that aren't in the build (the old README mentioned noise-meter scream detection — it's now on the roadmap, not in the pitch).
* Don't show a real personal phone number on the projector — use a teammate's demo SIM.
* Don't spend more than 30 s on the tech slide; judges remember the duress-PIN moment, not the package list.

---
Source for the statistic: NCRB *Crime in India 2024* (≈4.42 lakh cases of crimes against women). Re-check the exact figure on ncrb.gov.in before putting it on a slide.
