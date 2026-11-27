import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/native_bridge.dart';
import '../theme.dart';

enum _Stage { setup, waiting, ringing, active }

/// Schedules a realistic incoming call - a polite excuse to leave an
/// uncomfortable situation before it becomes an emergency.
class FakeCallScreen extends StatefulWidget {
  const FakeCallScreen({super.key});

  @override
  State<FakeCallScreen> createState() => _FakeCallScreenState();
}

class _FakeCallScreenState extends State<FakeCallScreen> {
  final _caller = TextEditingController(text: 'Mom');
  int _delay = 10;
  _Stage _stage = _Stage.setup;
  Timer? _timer;
  Timer? _buzz;
  int _elapsed = 0;

  @override
  void dispose() {
    _stopRinging();
    _timer?.cancel();
    _caller.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  String get _name => _caller.text.trim().isEmpty ? 'Mom' : _caller.text.trim();

  void _schedule() {
    FocusScope.of(context).unfocus();
    setState(() => _stage = _Stage.waiting);
    _timer = Timer(Duration(seconds: _delay), _ring);
  }

  void _ring() {
    if (!mounted) return;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    setState(() => _stage = _Stage.ringing);
    NativeBridge.startRingtone();
    NativeBridge.vibrate(const [0, 1000, 1000]);
    _buzz = Timer.periodic(const Duration(seconds: 2), (_) => NativeBridge.vibrate(const [0, 1000]));
  }

  void _stopRinging() {
    _buzz?.cancel();
    _buzz = null;
    NativeBridge.stopRingtone();
  }

  void _accept() {
    _stopRinging();
    setState(() {
      _stage = _Stage.active;
      _elapsed = 0;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsed++);
    });
  }

  void _end() {
    _stopRinging();
    _timer?.cancel();
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    switch (_stage) {
      case _Stage.setup:
        return _setup();
      case _Stage.waiting:
        return _waiting();
      case _Stage.ringing:
      case _Stage.active:
        return _callUi();
    }
  }

  Widget _setup() {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Fake call')),
      body: GlowBackground(
        child: SafeArea(
          child: ListView(padding: const EdgeInsets.all(20), children: [
            GlassCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const SectionLabel('Who is calling'),
                const SizedBox(height: 14),
                TextField(
                  controller: _caller,
                  style: const TextStyle(color: AppColors.textHi),
                  decoration: const InputDecoration(labelText: 'Caller name'),
                ),
                const SizedBox(height: 20),
                const SectionLabel('Ring in'),
                const SizedBox(height: 12),
                Wrap(spacing: 8, children: [
                  for (final s in const [5, 10, 30, 60])
                    ChoiceChip(
                      label: Text(s < 60 ? '${s}s' : '1 min'),
                      selected: _delay == s,
                      onSelected: (_) => setState(() => _delay = s),
                    ),
                ]),
              ]),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.rose,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _schedule,
              icon: const Icon(Icons.schedule_rounded),
              label: const Text('Schedule call'),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _waiting() {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Call from $_name in ${_delay}s',
              style: const TextStyle(color: Colors.white38, fontSize: 14)),
          const SizedBox(height: 12),
          TextButton(onPressed: _end, child: const Text('Cancel', style: TextStyle(color: Colors.white38))),
        ]),
      ),
    );
  }

  Widget _callUi() {
    final ringing = _stage == _Stage.ringing;
    final mm = (_elapsed ~/ 60).toString().padLeft(2, '0');
    final ss = (_elapsed % 60).toString().padLeft(2, '0');
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1C2A3A), Color(0xFF0B1118)],
          ),
        ),
        child: SafeArea(
          child: Column(children: [
            const SizedBox(height: 70),
            CircleAvatar(
              radius: 46,
              backgroundColor: const Color(0xFF3A5068),
              child: Text(_name.characters.first.toUpperCase(),
                  style: const TextStyle(fontSize: 38, color: Colors.white)),
            ),
            const SizedBox(height: 20),
            Text(_name, style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w400)),
            const SizedBox(height: 8),
            Text(ringing ? 'Mobile  ·  Incoming call' : '$mm:$ss',
                style: const TextStyle(color: Colors.white60, fontSize: 15)),
            const Spacer(),
            if (!ringing)
              const Padding(
                padding: EdgeInsets.only(bottom: 40),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  _CallIcon(icon: Icons.mic_off_rounded, label: 'Mute'),
                  _CallIcon(icon: Icons.dialpad_rounded, label: 'Keypad'),
                  _CallIcon(icon: Icons.volume_up_rounded, label: 'Speaker'),
                ]),
              ),
            Padding(
              padding: const EdgeInsets.only(bottom: 60),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                _RoundButton(color: const Color(0xFFE53935), icon: Icons.call_end_rounded, label: ringing ? 'Decline' : 'End', onTap: _end),
                if (ringing)
                  _RoundButton(color: const Color(0xFF43A047), icon: Icons.call_rounded, label: 'Accept', onTap: _accept),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.color, required this.icon, required this.label, required this.onTap});
  final Color color;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Material(
        color: color,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 72, height: 72, child: Icon(icon, color: Colors.white, size: 32)),
        ),
      ),
      const SizedBox(height: 8),
      Text(label, style: const TextStyle(color: Colors.white70, fontSize: 13)),
    ]);
  }
}

class _CallIcon extends StatelessWidget {
  const _CallIcon({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, color: Colors.white70, size: 28),
      const SizedBox(height: 6),
      Text(label, style: const TextStyle(color: Colors.white54, fontSize: 12)),
    ]);
  }
}
