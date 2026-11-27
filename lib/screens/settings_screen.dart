import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../config.dart';
import '../models/app_settings.dart';
import '../services/native_bridge.dart';
import '../services/sos_controller.dart';
import '../theme.dart';

/// Used both as first-run onboarding ([firstRun] = true) and as Settings.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.controller, this.firstRun = false});
  final SosController controller;
  final bool firstRun;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _ContactFields {
  _ContactFields(EmergencyContact c)
      : name = TextEditingController(text: c.name),
        phone = TextEditingController(text: c.phone);
  final TextEditingController name;
  final TextEditingController phone;

  void dispose() {
    name.dispose();
    phone.dispose();
  }
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  late final AppSettings _s = widget.controller.settings.copy();

  late final _name = TextEditingController(text: _s.userName);
  late final _email = TextEditingController(text: _s.alertEmail);
  late final _safeWord = TextEditingController(text: _s.safeWord);
  late final _safeLabel = TextEditingController(text: _s.safeLabel);
  late final _unsafeLabel = TextEditingController(text: _s.unsafeLabel);
  late final _pin = TextEditingController(text: _s.pin);
  late final _duressPin = TextEditingController(text: _s.duressPin);
  late final List<_ContactFields> _contacts = [
    for (final c in _s.contacts) _ContactFields(c),
    if (_s.contacts.isEmpty) _ContactFields(const EmergencyContact(name: '', phone: '')),
  ];

  bool _saving = false;
  bool get _android => NativeBridge.isAndroid;

  @override
  void dispose() {
    for (final c in [_name, _email, _safeWord, _safeLabel, _unsafeLabel, _pin, _duressPin]) {
      c.dispose();
    }
    for (final c in _contacts) {
      c.dispose();
    }
    super.dispose();
  }

  AppSettings _collect() {
    _s
      ..userName = _name.text.trim()
      ..alertEmail = _email.text.trim()
      ..safeWord = _safeWord.text.trim().toLowerCase()
      ..safeLabel = _safeLabel.text.trim()
      ..unsafeLabel = _unsafeLabel.text.trim()
      ..pin = _pin.text.trim()
      ..duressPin = _duressPin.text.trim()
      ..contacts = _contacts
          .map((c) => EmergencyContact(name: c.name.text.trim(), phone: c.phone.text.trim()))
          .where((c) => c.name.isNotEmpty || c.phone.isNotEmpty)
          .toList();
    return _s;
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final s = _collect();
    if (s.validContacts.isEmpty) {
      _toast('Add at least one emergency contact with a phone number.');
      return;
    }
    setState(() => _saving = true);
    if (widget.firstRun) {
      await widget.controller.completeOnboarding(s);
    } else {
      await widget.controller.updateSettings(s);
      if (mounted) Navigator.of(context).pop();
    }
    if (mounted) setState(() => _saving = false);
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  // ───────────────────────────────────────── build

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: widget.firstRun ? null : AppBar(title: const Text('Settings')),
      body: GlowBackground(
        child: SafeArea(
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                if (widget.firstRun) ..._intro(),
                _section('About you', [
                  TextFormField(
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    style: _inputStyle,
                    decoration: const InputDecoration(labelText: 'Your name (used in alerts)'),
                    validator: (v) => (v ?? '').trim().isEmpty ? 'Enter your name' : null,
                  ),
                ]),
                _section('Emergency contacts', [
                  for (var i = 0; i < _contacts.length; i++) _contactRow(i),
                  if (_contacts.length < AppConfig.maxContacts)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => setState(
                            () => _contacts.add(_ContactFields(const EmergencyContact(name: '', phone: '')))),
                        icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                        label: const Text('Add contact'),
                      ),
                    ),
                  const SizedBox(height: 4),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    style: _inputStyle,
                    decoration: const InputDecoration(labelText: 'Alert email (optional)'),
                    validator: (v) {
                      final t = (v ?? '').trim();
                      if (t.isEmpty) return null;
                      return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t) ? null : 'Invalid email';
                    },
                  ),
                ]),
                _section('Automatic triggers', [
                  _switch(
                    'Fall & struggle detection',
                    'Accelerometer watches for a fall or violent shaking, then starts a check-in countdown',
                    _s.motionDetection,
                    (v) => setState(() => _s.motionDetection = v),
                  ),
                  if (_s.motionDetection)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: SegmentedButton<Sensitivity>(
                        segments: const [
                          ButtonSegment(value: Sensitivity.low, label: Text('Low')),
                          ButtonSegment(value: Sensitivity.medium, label: Text('Medium')),
                          ButtonSegment(value: Sensitivity.high, label: Text('High')),
                        ],
                        selected: {_s.sensitivity},
                        onSelectionChanged: (v) => setState(() => _s.sensitivity = v.first),
                      ),
                    ),
                  _switch(
                    'Voice codeword',
                    _android
                        ? 'Say the codeword and SOS fires instantly - no countdown'
                        : 'Available on Android',
                    _s.voiceTrigger,
                    _android ? (v) => setState(() => _s.voiceTrigger = v) : null,
                  ),
                  if (_android && _s.voiceTrigger) ...[
                    TextFormField(
                      controller: _safeWord,
                      style: _inputStyle,
                      decoration: const InputDecoration(
                        labelText: 'Codeword',
                        helperText: 'Pick an unusual word you would never say by accident',
                        helperStyle: TextStyle(color: AppColors.textLow, fontSize: 11),
                      ),
                      validator: (v) => _s.voiceTrigger && (v ?? '').trim().length < 3
                          ? 'At least 3 letters'
                          : null,
                    ),
                    const SizedBox(height: 4),
                    _switch(
                      'Silent listening',
                      'Mutes media volume while listening so the recognizer beep never plays',
                      _s.silentListening,
                      (v) => setState(() => _s.silentListening = v),
                    ),
                  ],
                  if (_android)
                    _switch(
                      'Volume-button SOS',
                      'Press volume-down 3 times within 1.5 s (while the app is open)',
                      _s.volumeButtonTrigger,
                      (v) => setState(() => _s.volumeButtonTrigger = v),
                    ),
                  if (_android)
                    _switch(
                      'Background protection',
                      'Keeps detection running with the screen off (shows a notification)',
                      _s.backgroundGuard,
                      (v) => setState(() => _s.backgroundGuard = v),
                    ),
                  if (_android)
                    _switch(
                      'Power-button SOS',
                      _s.backgroundGuard
                          ? 'Press power 5 times within 3 s - works with the phone locked. '
                              "Turn off your phone's own Emergency SOS gesture to avoid both firing."
                          : 'Needs Background protection',
                      _s.powerButtonTrigger,
                      _s.backgroundGuard ? (v) => setState(() => _s.powerButtonTrigger = v) : null,
                    ),
                ]),
                _section('Disguised check-in', [
                  Text(
                    'After a fall or struggle you get ${_s.countdownSeconds}s to respond before SOS is sent. '
                    'The buttons use harmless labels so nobody else knows which one cancels.',
                    style: const TextStyle(color: AppColors.textLow, fontSize: 12),
                  ),
                  Slider(
                    value: _s.countdownSeconds.toDouble(),
                    min: 10,
                    max: AppConfig.maxCountdownSeconds.toDouble(),
                    divisions: (AppConfig.maxCountdownSeconds - 10) ~/ 5,
                    label: '${_s.countdownSeconds}s',
                    onChanged: (v) => setState(() => _s.countdownSeconds = v.round()),
                  ),
                  TextFormField(
                    controller: _safeLabel,
                    style: _inputStyle,
                    decoration: const InputDecoration(labelText: '"I am safe" button label'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _unsafeLabel,
                    style: _inputStyle,
                    decoration: const InputDecoration(labelText: '"Send SOS now" button label'),
                  ),
                ]),
                _section('When SOS fires', [
                  _switch(
                    'Auto-call first contact',
                    _android ? 'Places the call directly' : 'You will get a Call button',
                    _s.autoCall,
                    (v) => setState(() => _s.autoCall = v),
                  ),
                  _switch(
                    'Live location updates',
                    'SMS every ${AppConfig.liveUpdateInterval.inMinutes} min for '
                        '${AppConfig.maxLiveUpdates * AppConfig.liveUpdateInterval.inMinutes} min (Android)',
                    _s.liveTracking,
                    (v) => setState(() => _s.liveTracking = v),
                  ),
                  _switch(
                    'Low-battery location text',
                    'At 10% battery (not charging), contacts get your last location once - in case the phone dies',
                    _s.lowBatteryAlert,
                    _android ? (v) => setState(() => _s.lowBatteryAlert = v) : null,
                  ),
                  const SizedBox(height: 8),
                  const Text('Alert text language', style: TextStyle(color: AppColors.textHi, fontSize: 14)),
                  const SizedBox(height: 8),
                  SegmentedButton<SmsLanguage>(
                    segments: const [
                      ButtonSegment(value: SmsLanguage.english, label: Text('English')),
                      ButtonSegment(value: SmsLanguage.hindi, label: Text('हिन्दी')),
                      ButtonSegment(value: SmsLanguage.kannada, label: Text('ಕನ್ನಡ')),
                    ],
                    selected: {_s.smsLanguage},
                    onSelectionChanged: (v) => setState(() => _s.smsLanguage = v.first),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _s.smsLanguage == SmsLanguage.english
                        ? 'Shortest texts (about 2 SMS per alert).'
                        : 'Hindi/Kannada texts are longer (about 3-4 SMS per alert). Links stay in English. '
                            'Use "Send test SMS" to check how it looks.',
                    style: const TextStyle(color: AppColors.textLow, fontSize: 11.5),
                  ),
                  const SizedBox(height: 8),
                  _switch(
                    'Safe Walk texts',
                    'Tell contacts when a Safe Walk starts and when you arrive',
                    _s.safeWalkNotifyContacts,
                    (v) => setState(() => _s.safeWalkNotifyContacts = v),
                  ),
                  _switch(
                    'Record audio evidence',
                    'Saves a ${AppConfig.evidenceDuration.inSeconds}s clip on this phone',
                    _s.recordEvidence,
                    (v) => setState(() => _s.recordEvidence = v),
                  ),
                ]),
                _section('Security', [
                  const Text(
                    'PIN protects Settings and stopping an SOS. A duress PIN looks like it stops the SOS, '
                    'but keeps tracking silently and warns your contacts.',
                    style: TextStyle(color: AppColors.textLow, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: _pinField(_pin, 'PIN (optional)')),
                    const SizedBox(width: 12),
                    Expanded(child: _pinField(_duressPin, 'Duress PIN', isDuress: true)),
                  ]),
                ]),
                _section('Permissions & shortcuts', [
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        await widget.controller.requestPermissions();
                        if (mounted) _toast('Permissions checked');
                      },
                      icon: const Icon(Icons.verified_user_rounded, size: 18),
                      label: const Text('Grant permissions'),
                    ),
                    if (_android)
                      OutlinedButton.icon(
                        onPressed: () async {
                          final ok = await NativeBridge.requestAddTile();
                          if (mounted) {
                            _toast(ok
                                ? 'SOS tile is in your Quick Settings'
                                : 'Add it manually: pull down Quick Settings, tap the pencil/edit icon, drag "SOS" in');
                          }
                        },
                        icon: const Icon(Icons.dashboard_customize_rounded, size: 18),
                        label: const Text('Add SOS tile'),
                      ),
                    OutlinedButton.icon(
                      onPressed: openAppSettings,
                      icon: const Icon(Icons.settings_applications_rounded, size: 18),
                      label: const Text('App settings'),
                    ),
                  ]),
                ]),
                if (!widget.firstRun) _demoSection(),
                const SizedBox(height: 8),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.rose,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: _saving ? null : _save,
                  child: Text(_saving
                      ? 'Saving...'
                      : widget.firstRun
                          ? 'Save & start protection'
                          : 'Save'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _intro() => [
        const SizedBox(height: 12),
        const Icon(Icons.shield_rounded, color: AppColors.roseSoft, size: 48),
        const SizedBox(height: 12),
        const Text('Set up Fox-Hound',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textHi, fontSize: 26, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        const Text(
          'Fox-Hound watches for falls, struggles and your secret codeword, and alerts your '
          'trusted contacts with your live location - even if you cannot reach your phone.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textMid, fontSize: 13, height: 1.4),
        ),
        const SizedBox(height: 20),
      ];

  Widget _demoSection() {
    final c = widget.controller;
    return _section('Test & demo', [
      Wrap(spacing: 8, runSpacing: 8, children: [
        OutlinedButton.icon(
          onPressed: () async {
            final n = await c.sendTestAlert();
            if (mounted) _toast(n > 0 ? 'Test SMS sent to $n contact(s)' : 'Could not send test SMS');
          },
          icon: const Icon(Icons.sms_rounded, size: 18),
          label: const Text('Send test SMS'),
        ),
        OutlinedButton.icon(
          onPressed: () => c.startCountdown('Fall detected (demo)'),
          icon: const Icon(Icons.personal_injury_rounded, size: 18),
          label: const Text('Simulate fall'),
        ),
        if (c.silentTrackingActive)
          OutlinedButton.icon(
            onPressed: () async {
              await c.stopSilentTracking();
              if (mounted) setState(() {});
            },
            icon: const Icon(Icons.location_off_rounded, size: 18),
            label: const Text('Stop silent tracking'),
          ),
      ]),
    ]);
  }

  // ───────────────────────────────────────── helpers

  static const _inputStyle = TextStyle(color: AppColors.textHi, fontSize: 14);

  Widget _section(String title, List<Widget> children) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionLabel(title),
          const SizedBox(height: 14),
          ...children,
        ]),
      ),
    );
  }

  Widget _switch(String title, String subtitle, bool value, ValueChanged<bool>? onChanged) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      value: value,
      onChanged: onChanged,
      title: Text(title, style: const TextStyle(color: AppColors.textHi, fontSize: 14)),
      subtitle: Text(subtitle, style: const TextStyle(color: AppColors.textLow, fontSize: 11.5)),
    );
  }

  Widget _contactRow(int i) {
    final c = _contacts[i];
    return Padding(
      key: ObjectKey(c),
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          flex: 4,
          child: TextFormField(
            controller: c.name,
            textCapitalization: TextCapitalization.words,
            style: _inputStyle,
            decoration: InputDecoration(labelText: i == 0 ? 'Name (called first)' : 'Name'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 5,
          child: TextFormField(
            controller: c.phone,
            keyboardType: TextInputType.phone,
            style: _inputStyle,
            decoration: const InputDecoration(labelText: 'Phone (+91...)'),
            validator: (v) {
              final digits = (v ?? '').replaceAll(RegExp(r'[^0-9+]'), '');
              if (digits.isEmpty) return i == 0 ? 'Required' : null;
              return digits.length < 6 ? 'Too short' : null;
            },
          ),
        ),
        if (_contacts.length > 1)
          IconButton(
            tooltip: 'Remove',
            icon: const Icon(Icons.close_rounded, color: AppColors.textLow, size: 20),
            onPressed: () {
              final removed = _contacts[i];
              setState(() => _contacts.removeAt(i));
              // Dispose after the fields using these controllers are unmounted.
              WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
            },
          ),
      ]),
    );
  }

  Widget _pinField(TextEditingController ctrl, String label, {bool isDuress = false}) {
    return TextFormField(
      controller: ctrl,
      obscureText: true,
      keyboardType: TextInputType.number,
      maxLength: 6,
      style: _inputStyle,
      decoration: InputDecoration(labelText: label, counterText: ''),
      validator: (v) {
        final t = (v ?? '').trim();
        if (t.isEmpty) return null;
        if (!RegExp(r'^\d{4,6}$').hasMatch(t)) return '4-6 digits';
        if (isDuress) {
          if (_pin.text.trim().isEmpty) return 'Set a PIN first';
          if (t == _pin.text.trim()) return 'Must differ';
        }
        return null;
      },
    );
  }
}
