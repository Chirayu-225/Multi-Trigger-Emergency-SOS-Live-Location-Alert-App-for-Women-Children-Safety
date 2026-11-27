import 'package:flutter/material.dart';

import '../services/sos_controller.dart';
import '../theme.dart';
import '../widgets/pin_dialog.dart';

/// Shared "I've arrived" flow (used here and on the home screen card).
/// Real PIN = normal check-in. Duress PIN = looks normal, silent alert starts.
Future<void> checkInSafeWalk(BuildContext context, SosController c) async {
  final s = c.settings;
  final result = await askPin(
    context,
    pin: s.pin,
    duressPin: s.duressPin,
    allowDuress: true,
    title: 'PIN to check in',
  );
  if (!context.mounted) return;
  switch (result) {
    case PinResult.ok:
      await c.arriveSafeWalk();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Checked in. Glad you made it!')));
      }
      break;
    case PinResult.duress:
      await c.arriveSafeWalk(duress: true);
      if (context.mounted) {
        // Same message as a normal check-in, so an onlooker sees nothing unusual.
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Checked in. Glad you made it!')));
      }
      break;
    case PinResult.wrong:
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Wrong PIN')));
      break;
    case PinResult.cancelled:
      break;
  }
}

String formatRemaining(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final sec = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$sec' : '$m:$sec';
}

class SafeWalkScreen extends StatefulWidget {
  const SafeWalkScreen({super.key, required this.controller});
  final SosController controller;

  @override
  State<SafeWalkScreen> createState() => _SafeWalkScreenState();
}

class _SafeWalkScreenState extends State<SafeWalkScreen> {
  static const _places = ['Home', 'Hostel', 'College', 'Office', "Friend's place"];
  static const _durations = [1, 10, 15, 20, 30, 45, 60]; // 1 min = quick demo

  final _dest = TextEditingController(text: 'Home');
  int _minutes = 20;
  bool _starting = false;

  SosController get c => widget.controller;

  @override
  void dispose() {
    _dest.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    FocusScope.of(context).unfocus();
    setState(() => _starting = true);
    await c.startSafeWalk(_dest.text, Duration(minutes: _minutes));
    if (mounted) setState(() => _starting = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Safe Walk')),
      body: GlowBackground(
        child: SafeArea(
          child: ListenableBuilder(
            listenable: c,
            builder: (context, _) => c.safeWalkActive ? _active() : _setup(),
          ),
        ),
      ),
    );
  }

  Widget _setup() {
    final notify = c.settings.safeWalkNotifyContacts && c.settings.phoneNumbers.isNotEmpty;
    return ListView(padding: const EdgeInsets.all(20), children: [
      const Text(
        "Walking home late or taking a cab? Set a timer. If you don't check in when it runs out, "
        'Fox-Hound asks if you are okay and then sends an SOS with your location.',
        style: TextStyle(color: AppColors.textMid, fontSize: 13, height: 1.4),
      ),
      const SizedBox(height: 18),
      GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SectionLabel('Where to'),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final p in _places)
              ChoiceChip(
                label: Text(p),
                selected: _dest.text == p,
                onSelected: (_) => setState(() => _dest.text = p),
              ),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _dest,
            style: const TextStyle(color: AppColors.textHi),
            decoration: const InputDecoration(labelText: 'Destination'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 20),
          const SectionLabel('Expected time'),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in _durations)
              ChoiceChip(
                label: Text('$m min'),
                selected: _minutes == m,
                onSelected: (_) => setState(() => _minutes = m),
              ),
          ]),
        ]),
      ),
      const SizedBox(height: 12),
      Text(
        notify
            ? 'Your contacts will get a text when you start and when you arrive.'
            : 'Contacts are only alerted if you miss the check-in.',
        style: const TextStyle(color: AppColors.textLow, fontSize: 12),
      ),
      const SizedBox(height: 20),
      FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.rose,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        onPressed: _starting ? null : _start,
        icon: const Icon(Icons.directions_walk_rounded),
        label: Text(_starting ? 'Starting...' : 'Start Safe Walk'),
      ),
    ]);
  }

  Widget _active() {
    final left = c.safeWalkRemaining;
    final urgent = left <= const Duration(minutes: 2);
    final color = urgent ? AppColors.amber : AppColors.safe;
    return ListView(padding: const EdgeInsets.all(24), children: [
      const SizedBox(height: 20),
      Icon(Icons.directions_walk_rounded, size: 56, color: color),
      const SizedBox(height: 12),
      Text('On the way to ${c.safeWalkDestination ?? ''}',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textHi, fontSize: 20, fontWeight: FontWeight.w600)),
      const SizedBox(height: 24),
      Text(formatRemaining(left),
          textAlign: TextAlign.center,
          style: TextStyle(color: color, fontSize: 64, fontWeight: FontWeight.w200, letterSpacing: 2)),
      Text(urgent ? 'Check in now or an alert will start' : 'left to check in',
          textAlign: TextAlign.center,
          style: TextStyle(color: color.withValues(alpha: 0.8), fontSize: 13)),
      const SizedBox(height: 36),
      FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.safe,
          foregroundColor: Colors.black,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        onPressed: () => checkInSafeWalk(context, c),
        icon: const Icon(Icons.home_rounded),
        label: const Text("I've arrived"),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textMid,
          side: const BorderSide(color: AppColors.glassBorder),
          padding: const EdgeInsets.symmetric(vertical: 14),
        ),
        onPressed: () => c.extendSafeWalk(const Duration(minutes: 10)),
        icon: const Icon(Icons.more_time_rounded),
        label: const Text('Running late: +10 min'),
      ),
      const SizedBox(height: 28),
      Center(
        child: OutlineAction(
          label: 'I need help now',
          color: AppColors.danger,
          icon: Icons.sos_rounded,
          onTap: () => c.fireSos('SOS during Safe Walk to ${c.safeWalkDestination ?? ''}'),
        ),
      ),
      const SizedBox(height: 16),
      const Text(
        'You can leave this screen or lock your phone - the timer keeps running.',
        textAlign: TextAlign.center,
        style: TextStyle(color: AppColors.textLow, fontSize: 12),
      ),
    ]);
  }
}
