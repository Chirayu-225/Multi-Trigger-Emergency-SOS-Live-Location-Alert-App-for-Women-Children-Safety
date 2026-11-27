package com.foxhound.safety

import android.Manifest
import android.annotation.SuppressLint
import android.app.StatusBarManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.media.AudioManager
import android.media.Ringtone
import android.media.RingtoneManager
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.provider.Telephony
import android.speech.SpeechRecognizer
import android.telecom.TelecomManager
import android.telephony.SmsManager
import android.telephony.SubscriptionManager
import android.util.Log
import android.view.KeyEvent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

/**
 * Native bridge for Fox-Hound.
 *
 * Dart -> Kotlin methods (channel "com.foxhound.safety/native"):
 *   isSpeechAvailable, startListening{phrase, silent}, stopListening,
 *   sendSms{numbers, message}, placeCall{number},
 *   startGuard, stopGuard, showDistressAlert{seconds}, cancelDistressAlert,
 *   setVolumeTrigger{enabled}, setPowerTrigger{enabled}, startSmsListening, stopSmsListening,
 *   takeLaunchAction, requestAddTile, startSiren{strobe}, stopSiren, isCharging,
 *   batteryLevel, startRingtone, stopRingtone, vibrate{pattern}
 *
 * Kotlin -> Dart events:
 *   wakeTriggered(text), wakeStatus(text), wakeError(text),
 *   volumeTrigger(), powerTrigger(), tileTrigger(), smsReceived(json {from, body}),
 *   notificationAction(action)
 */
class MainActivity : FlutterActivity() {

    companion object {
        const val CHANNEL = "com.foxhound.safety/native"
        const val EXTRA_ACTION = "fh_action"
        private const val TAG = "FoxHound"
        private const val RESTART_DELAY_MS = 300L
        private const val VOLUME_WINDOW_MS = 1500L
        private const val VOLUME_PRESSES = 3
    }

    private var channel: MethodChannel? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    // ── Voice trigger state
    private var speechRecognizer: SpeechRecognizer? = null
    private var isListening = false
    private var shouldRestart = false
    private var triggerPhrase = "samosa"
    private var silentListening = true
    private var mediaMutedByUs = false

    // ── Volume-key trigger state
    private var volumeTriggerEnabled = false
    private val volumePresses = ArrayDeque<Long>()

    // ── Fake call ringtone
    private var ringtone: Ringtone? = null

    // ── Incoming SMS (contact acknowledgement during an SOS)
    private var smsReceiver: BroadcastReceiver? = null

    // ── Siren + torch strobe
    private var sirenTrack: AudioTrack? = null
    private var savedAlarmVolume = -1
    private var torchCameraId: String? = null
    private var torchOn = false
    private val strobeRunnable = object : Runnable {
        override fun run() {
            setTorch(!torchOn)
            mainHandler.postDelayed(this, 120L)
        }
    }

    // ── Action the activity was cold-started with (e.g. "sos" from the tile)
    private var launchAction: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) launchAction = intent?.getStringExtra(EXTRA_ACTION)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).also {
            it.setMethodCallHandler { call, result -> onMethodCall(call, result) }
        }
        // Power-button gesture is detected in GuardService; forward it to Dart.
        GuardService.powerListener = { notifyFlutter("powerTrigger", "") }
        // Quick Settings tile tap while the app is alive.
        SosTileService.listener = { notifyFlutter("tileTrigger", "") }
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "isSpeechAvailable" -> result.success(SpeechRecognizer.isRecognitionAvailable(this))
                "startListening" -> {
                    triggerPhrase = normalize(call.argument<String>("phrase") ?: triggerPhrase)
                    silentListening = call.argument<Boolean>("silent") ?: true
                    shouldRestart = true
                    if (silentListening) setMediaMuted(true)
                    startSpeechRecognizer()
                    result.success(true)
                }
                "stopListening" -> {
                    shouldRestart = false
                    stopSpeechRecognizer()
                    setMediaMuted(false)
                    result.success(true)
                }
                "sendSms" -> {
                    val numbers = call.argument<List<String>>("numbers") ?: emptyList()
                    val message = call.argument<String>("message") ?: ""
                    result.success(sendSms(numbers, message))
                }
                "placeCall" -> result.success(placeCall(call.argument<String>("number") ?: ""))
                "startGuard" -> result.success(GuardService.start(this))
                "stopGuard" -> {
                    GuardService.stop(this)
                    result.success(true)
                }
                "showDistressAlert" -> {
                    GuardService.showDistressNotification(this, call.argument<Int>("seconds") ?: 20)
                    result.success(true)
                }
                "cancelDistressAlert" -> {
                    GuardService.cancelDistressNotification(this)
                    result.success(true)
                }
                "setVolumeTrigger" -> {
                    volumeTriggerEnabled = call.argument<Boolean>("enabled") ?: false
                    volumePresses.clear()
                    result.success(true)
                }
                "setPowerTrigger" -> {
                    GuardService.powerTriggerEnabled = call.argument<Boolean>("enabled") ?: true
                    result.success(true)
                }
                "takeLaunchAction" -> {
                    result.success(launchAction)
                    launchAction = null
                }
                "requestAddTile" -> requestAddTile(result)
                "startSiren" -> {
                    startSiren(call.argument<Boolean>("strobe") ?: true)
                    result.success(true)
                }
                "stopSiren" -> {
                    stopSiren()
                    result.success(true)
                }
                "moveToBackground" -> result.success(moveTaskToBack(true))
                "isCharging" -> {
                    val bm = getSystemService(BATTERY_SERVICE) as? BatteryManager
                    result.success(bm?.isCharging ?: false)
                }
                "startSmsListening" -> result.success(startSmsListening())
                "stopSmsListening" -> {
                    stopSmsListening()
                    result.success(true)
                }
                "batteryLevel" -> {
                    val bm = getSystemService(BATTERY_SERVICE) as? BatteryManager
                    result.success(bm?.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY))
                }
                "startRingtone" -> {
                    startRingtone()
                    result.success(true)
                }
                "stopRingtone" -> {
                    stopRingtone()
                    result.success(true)
                }
                "vibrate" -> {
                    val pattern = call.argument<List<Number>>("pattern") ?: listOf(0, 400)
                    vibrate(pattern.map { it.toLong() }.toLongArray())
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            Log.e(TAG, "Method ${call.method} failed", e)
            result.error("NATIVE_ERROR", e.message, null)
        }
    }

    // ════════════════════════════════════════════════
    // SMS + CALL
    // ════════════════════════════════════════════════

    /**
     * SmsManager bound to a usable SIM. On dual-SIM phones set to "Ask every
     * time" there is no default SMS subscription and the plain default manager
     * can fail silently, so fall back to the first active SIM.
     */
    @SuppressLint("MissingPermission")
    @Suppress("DEPRECATION")
    private fun smsManager(): SmsManager {
        val base: SmsManager = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            getSystemService(SmsManager::class.java) ?: SmsManager.getDefault()
        } else {
            SmsManager.getDefault()
        }
        var subId = SubscriptionManager.getDefaultSmsSubscriptionId()
        if (subId == SubscriptionManager.INVALID_SUBSCRIPTION_ID &&
            checkSelfPermission(Manifest.permission.READ_PHONE_STATE) == PackageManager.PERMISSION_GRANTED
        ) {
            subId = try {
                getSystemService(SubscriptionManager::class.java)
                    ?.activeSubscriptionInfoList
                    ?.firstOrNull()
                    ?.subscriptionId
                    ?: SubscriptionManager.INVALID_SUBSCRIPTION_ID
            } catch (e: Exception) {
                SubscriptionManager.INVALID_SUBSCRIPTION_ID
            }
        }
        if (subId == SubscriptionManager.INVALID_SUBSCRIPTION_ID) return base
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                base.createForSubscriptionId(subId)
            } else {
                SmsManager.getSmsManagerForSubscriptionId(subId)
            }
        } catch (e: Exception) {
            base
        }
    }

    private fun sendSms(numbers: List<String>, message: String): Int {
        if (message.isBlank() || numbers.isEmpty()) return 0
        if (checkSelfPermission(Manifest.permission.SEND_SMS) != PackageManager.PERMISSION_GRANTED) {
            Log.w(TAG, "SEND_SMS not granted")
            return 0
        }
        val sms = smsManager()
        var sent = 0
        for (raw in numbers) {
            val number = raw.trim()
            if (number.isEmpty()) continue
            try {
                val parts = sms.divideMessage(message)
                sms.sendMultipartTextMessage(number, null, parts, null, null)
                sent++
            } catch (e: Exception) {
                Log.e(TAG, "SMS to $number failed", e)
            }
        }
        return sent
    }

    @SuppressLint("MissingPermission")
    private fun placeCall(number: String): Boolean {
        if (number.isBlank()) return false
        val uri = Uri.fromParts("tel", number.trim(), null)
        val canCall = checkSelfPermission(Manifest.permission.CALL_PHONE) == PackageManager.PERMISSION_GRANTED
        // TelecomManager.placeCall works while the phone is locked / the app is
        // in the background (power x5, tile, Safe Walk expiry). Starting the
        // ACTION_CALL activity from the background is blocked on Android 10+.
        if (canCall) {
            try {
                val telecom = getSystemService(TelecomManager::class.java)
                if (telecom != null) {
                    telecom.placeCall(uri, Bundle())
                    return true
                }
            } catch (e: Exception) {
                Log.w(TAG, "TelecomManager.placeCall failed, falling back to ACTION_CALL", e)
            }
        }
        val intent = Intent(if (canCall) Intent.ACTION_CALL else Intent.ACTION_DIAL, uri)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return try {
            startActivity(intent)
            true
        } catch (e: Exception) {
            Log.e(TAG, "Call failed", e)
            false
        }
    }

    // ════════════════════════════════════════════════
    // SIREN (synthesised, alarm stream, max volume) + TORCH STROBE
    // ════════════════════════════════════════════════

    private fun startSiren(strobe: Boolean) {
        stopSiren()
        // 1.2 s up-down sweep 700 -> 1600 -> 700 Hz, looped. Synthesised so it
        // needs no sound file and plays even in silent mode (alarm stream).
        val sampleRate = 44100
        val n = (sampleRate * 1.2).toInt()
        val buf = ShortArray(n)
        var phase = 0.0
        for (i in 0 until n) {
            val t = i.toDouble() / n
            val sweep = if (t < 0.5) t * 2 else (1 - t) * 2
            val freq = 700.0 + 900.0 * sweep
            phase += 2 * Math.PI * freq / sampleRate
            buf[i] = (Math.sin(phase) * Short.MAX_VALUE * 0.9).toInt().toShort()
        }
        try {
            val am = getSystemService(AUDIO_SERVICE) as AudioManager
            savedAlarmVolume = am.getStreamVolume(AudioManager.STREAM_ALARM)
            am.setStreamVolume(AudioManager.STREAM_ALARM, am.getStreamMaxVolume(AudioManager.STREAM_ALARM), 0)
        } catch (e: Exception) {
            Log.w(TAG, "Could not raise alarm volume", e)
        }
        try {
            val track = AudioTrack(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
                AudioFormat.Builder()
                    .setSampleRate(sampleRate)
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .build(),
                n * 2,
                AudioTrack.MODE_STATIC,
                AudioManager.AUDIO_SESSION_ID_GENERATE
            )
            track.write(buf, 0, n)
            track.setLoopPoints(0, n, -1)
            track.play()
            sirenTrack = track
        } catch (e: Exception) {
            Log.e(TAG, "Siren failed", e)
        }
        if (strobe) {
            torchCameraId = findTorchCamera()
            if (torchCameraId != null) mainHandler.post(strobeRunnable)
        }
    }

    private fun stopSiren() {
        mainHandler.removeCallbacks(strobeRunnable)
        setTorch(false)
        sirenTrack?.let {
            try { it.stop() } catch (_: Exception) {}
            it.release()
        }
        sirenTrack = null
        if (savedAlarmVolume >= 0) {
            try {
                val am = getSystemService(AUDIO_SERVICE) as AudioManager
                am.setStreamVolume(AudioManager.STREAM_ALARM, savedAlarmVolume, 0)
            } catch (_: Exception) {}
            savedAlarmVolume = -1
        }
    }

    private fun findTorchCamera(): String? = try {
        val cm = getSystemService(CAMERA_SERVICE) as CameraManager
        cm.cameraIdList.firstOrNull { id ->
            cm.getCameraCharacteristics(id).get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
        }
    } catch (e: Exception) {
        null
    }

    private fun setTorch(on: Boolean) {
        val id = torchCameraId ?: return
        try {
            (getSystemService(CAMERA_SERVICE) as CameraManager).setTorchMode(id, on)
            torchOn = on
        } catch (_: Exception) {}
    }

    // ════════════════════════════════════════════════
    // QUICK SETTINGS TILE
    // ════════════════════════════════════════════════

    /** Android 13+: system dialog "Add Fox-Hound SOS to Quick Settings?". */
    private fun requestAddTile(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(false)
            return
        }
        val sbm = getSystemService(StatusBarManager::class.java)
        if (sbm == null) {
            result.success(false)
            return
        }
        var replied = false
        try {
            sbm.requestAddTileService(
                ComponentName(this, SosTileService::class.java),
                "Fox-Hound SOS",
                Icon.createWithResource("android", android.R.drawable.ic_dialog_alert),
                mainExecutor
            ) { code ->
                if (!replied) {
                    replied = true
                    result.success(
                        code == StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ADDED ||
                            code == StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ALREADY_ADDED
                    )
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "requestAddTileService failed", e)
            if (!replied) {
                replied = true
                result.success(false)
            }
        }
    }

    // ════════════════════════════════════════════════
    // INCOMING SMS -> contact acknowledgement
    // ════════════════════════════════════════════════

    private fun startSmsListening(): Boolean {
        if (smsReceiver != null) return true
        if (checkSelfPermission(Manifest.permission.RECEIVE_SMS) != PackageManager.PERMISSION_GRANTED) {
            Log.w(TAG, "RECEIVE_SMS not granted; acknowledgements disabled")
            return false
        }
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
                val parts = try {
                    Telephony.Sms.Intents.getMessagesFromIntent(intent)
                } catch (e: Exception) {
                    null
                }
                if (parts == null || parts.isEmpty()) return
                val from = parts[0]?.originatingAddress ?: return
                val body = parts.joinToString("") { it?.messageBody ?: "" }
                val payload = JSONObject().put("from", from).put("body", body).toString()
                notifyFlutter("smsReceived", payload)
            }
        }
        val filter = IntentFilter(Telephony.Sms.Intents.SMS_RECEIVED_ACTION)
        return try {
            // SMS_RECEIVED comes from the telephony app, so the receiver must be exported.
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                applicationContext.registerReceiver(receiver, filter, Context.RECEIVER_EXPORTED)
            } else {
                applicationContext.registerReceiver(receiver, filter)
            }
            smsReceiver = receiver
            true
        } catch (e: Exception) {
            Log.e(TAG, "Could not register SMS receiver", e)
            false
        }
    }

    private fun stopSmsListening() {
        val r = smsReceiver ?: return
        try { applicationContext.unregisterReceiver(r) } catch (_: Exception) {}
        smsReceiver = null
    }

    // ════════════════════════════════════════════════
    // VOICE TRIGGER (continuous SpeechRecognizer)
    // ════════════════════════════════════════════════

    private fun normalize(text: String): String =
        text.lowercase().replace(Regex("[^a-z0-9]+"), " ").trim()

    private fun startSpeechRecognizer() {
        if (isListening) return
        if (!SpeechRecognizer.isRecognitionAvailable(this)) {
            notifyFlutter("wakeError", "Speech recognition not available on this device")
            return
        }
        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            notifyFlutter("wakeError", "Microphone permission denied")
            return
        }
        speechRecognizer?.destroy()
        speechRecognizer = SpeechRecognizer.createSpeechRecognizer(applicationContext).also {
            it.setRecognitionListener(recognitionListener)
        }
        beginListening()
    }

    private fun stopSpeechRecognizer() {
        isListening = false
        mainHandler.removeCallbacks(restartRunnable)
        try {
            speechRecognizer?.stopListening()
            speechRecognizer?.destroy()
        } catch (_: Exception) {
        }
        speechRecognizer = null
    }

    private fun beginListening() {
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, "en-IN")
            putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, packageName)
            putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_MINIMUM_LENGTH_MILLIS, 800L)
            putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 2000L)
            putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, 2000L)
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 5)
        }
        isListening = true
        speechRecognizer?.startListening(intent)
    }

    private val restartRunnable = Runnable {
        if (shouldRestart && !isListening) startSpeechRecognizer()
    }

    private fun scheduleRestart(delayMs: Long = RESTART_DELAY_MS) {
        if (!shouldRestart) return
        mainHandler.removeCallbacks(restartRunnable)
        mainHandler.postDelayed(restartRunnable, delayMs)
    }

    /** Whole-word / whole-phrase match, so "samosas" or "helpful" don't fire. */
    private fun checkForTrigger(text: String): Boolean {
        if (triggerPhrase.isEmpty()) return false
        val heard = " " + normalize(text) + " "
        if (!heard.contains(" $triggerPhrase ")) return false
        shouldRestart = false
        stopSpeechRecognizer()
        setMediaMuted(false)
        notifyFlutter("wakeTriggered", heard.trim())
        return true
    }

    private val recognitionListener = object : RecognitionListener {
        override fun onReadyForSpeech(params: Bundle?) = notifyFlutter("wakeStatus", "listening")

        override fun onPartialResults(partialResults: Bundle?) {
            val partial = partialResults
                ?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                ?.firstOrNull() ?: return
            checkForTrigger(partial)
        }

        override fun onResults(results: Bundle?) {
            isListening = false
            val matches = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION) ?: arrayListOf()
            for (candidate in matches) {
                if (checkForTrigger(candidate)) return
            }
            scheduleRestart()
        }

        override fun onError(error: Int) {
            isListening = false
            when (error) {
                SpeechRecognizer.ERROR_NO_MATCH,
                SpeechRecognizer.ERROR_SPEECH_TIMEOUT,
                SpeechRecognizer.ERROR_CLIENT -> scheduleRestart()

                SpeechRecognizer.ERROR_RECOGNIZER_BUSY -> {
                    try { speechRecognizer?.destroy() } catch (_: Exception) {}
                    speechRecognizer = null
                    scheduleRestart(1000L)
                }

                SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> {
                    shouldRestart = false
                    setMediaMuted(false)
                    notifyFlutter("wakeError", "Microphone permission denied")
                }

                else -> {
                    notifyFlutter("wakeError", "Recognizer error code: $error")
                    scheduleRestart(1500L)
                }
            }
        }

        override fun onBeginningOfSpeech() {}
        override fun onRmsChanged(rmsdB: Float) {}
        override fun onBufferReceived(buffer: ByteArray?) {}
        override fun onEndOfSpeech() { isListening = false }
        override fun onEvent(eventType: Int, params: Bundle?) {}
    }

    /**
     * Google's recognizer plays a "ding" every time it restarts, which gives the
     * app away. "Silent listening" mutes the media stream while listening.
     * Pressing volume-up restores sound at any time.
     */
    private fun setMediaMuted(muted: Boolean) {
        if (muted == mediaMutedByUs) return
        try {
            val am = getSystemService(AUDIO_SERVICE) as AudioManager
            am.adjustStreamVolume(
                AudioManager.STREAM_MUSIC,
                if (muted) AudioManager.ADJUST_MUTE else AudioManager.ADJUST_UNMUTE,
                0
            )
            mediaMutedByUs = muted
        } catch (e: Exception) {
            Log.w(TAG, "Could not change media mute state", e)
        }
    }

    // ════════════════════════════════════════════════
    // VOLUME-DOWN x3 TRIGGER (while app is open)
    // ════════════════════════════════════════════════

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (volumeTriggerEnabled &&
            event.keyCode == KeyEvent.KEYCODE_VOLUME_DOWN &&
            event.action == KeyEvent.ACTION_DOWN &&
            event.repeatCount == 0
        ) {
            val now = System.currentTimeMillis()
            volumePresses.addLast(now)
            while (volumePresses.isNotEmpty() && now - volumePresses.first() > VOLUME_WINDOW_MS) {
                volumePresses.removeFirst()
            }
            if (volumePresses.size >= VOLUME_PRESSES) {
                volumePresses.clear()
                notifyFlutter("volumeTrigger", "")
            }
        }
        return super.dispatchKeyEvent(event)
    }

    // ════════════════════════════════════════════════
    // NOTIFICATION ACTIONS ("I'm safe" / open)
    // ════════════════════════════════════════════════

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val action = intent.getStringExtra(EXTRA_ACTION) ?: return
        GuardService.cancelDistressNotification(this)
        notifyFlutter("notificationAction", action)
    }

    // ════════════════════════════════════════════════
    // FAKE CALL RINGTONE + VIBRATION
    // ════════════════════════════════════════════════

    private fun startRingtone() {
        stopRingtone()
        val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE) ?: return
        ringtone = RingtoneManager.getRingtone(applicationContext, uri)?.also {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) it.isLooping = true
            it.play()
        }
    }

    private fun stopRingtone() {
        try { ringtone?.stop() } catch (_: Exception) {}
        ringtone = null
    }

    @Suppress("DEPRECATION")
    private fun vibrate(pattern: LongArray) {
        val vibrator: Vibrator? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (getSystemService(VIBRATOR_MANAGER_SERVICE) as? VibratorManager)?.defaultVibrator
        } else {
            getSystemService(VIBRATOR_SERVICE) as? Vibrator
        }
        if (vibrator == null || !vibrator.hasVibrator()) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vibrator.vibrate(VibrationEffect.createWaveform(pattern, -1))
        } else {
            vibrator.vibrate(pattern, -1)
        }
    }

    // ════════════════════════════════════════════════

    private fun notifyFlutter(event: String, data: String) {
        mainHandler.post { channel?.invokeMethod(event, data) }
    }

    override fun onDestroy() {
        GuardService.powerListener = null
        SosTileService.listener = null
        stopSiren()
        stopSmsListening()
        shouldRestart = false
        stopSpeechRecognizer()
        setMediaMuted(false)
        stopRingtone()
        GuardService.stop(this)
        super.onDestroy()
    }
}
