import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/native_bridge.dart';
import '../services/sos_controller.dart';
import '../widgets/hold_button.dart';

/// Loud mode - the opposite of stealth. For when drawing attention is the
/// safest option: full-volume siren (even in silent mode), torch strobe and a
/// flashing screen. Hold to stop, so it can't be silenced with a quick tap.
class SirenScreen extends StatefulWidget {
  const SirenScreen({super.key, required this.controller});
  final SosController controller;

  @override
  State<SirenScreen> createState() => _SirenScreenState();
}

class _SirenScreenState extends State<SirenScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _flash =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 260))..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    widget.controller.sirenActive = true;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    NativeBridge.startSiren(strobe: true);
    HapticFeedback.heavyImpact();
  }

  @override
  void dispose() {
    widget.controller.sirenActive = false;
    NativeBridge.stopSiren();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _flash.dispose();
    super.dispose();
  }

  void _sendSos() {
    // reveal: false keeps the siren on screen while the SOS runs underneath.
    widget.controller.fireSos('Siren activated', reveal: false);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final sosActive = c.phase == Phase.sos;
    return PopScope(
      canPop: false, // stop only with the hold button
      child: Scaffold(
        body: AnimatedBuilder(
          animation: _flash,
          builder: (context, child) => Container(
            color: Color.lerp(const Color(0xFFD50000), Colors.white, _flash.value),
            child: child,
          ),
          child: SafeArea(
            child: Column(children: [
              const Spacer(),
              const Icon(Icons.campaign_rounded, size: 110, color: Colors.black),
              const SizedBox(height: 8),
              const Text('HELP!',
                  style: TextStyle(color: Colors.black, fontSize: 72, fontWeight: FontWeight.w900, letterSpacing: 6)),
              if (!NativeBridge.isAndroid)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('Siren sound and torch need Android', style: TextStyle(color: Colors.black54)),
                ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.black,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: sosActive ? null : _sendSos,
                    icon: Icon(sosActive ? Icons.check_rounded : Icons.sos_rounded),
                    label: Text(sosActive ? 'SOS sent to contacts' : 'Also send SOS'),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              HoldDetector(
                duration: const Duration(milliseconds: 1500),
                onComplete: () => Navigator.of(context).pop(), // pop() bypasses canPop: false
                builder: (context, progress) => Container(
                  margin: const EdgeInsets.symmetric(horizontal: 28),
                  height: 54,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.black54),
                  ),
                  child: Stack(children: [
                    FractionallySizedBox(
                      widthFactor: progress,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                    const Center(
                      child: Text('Hold to stop',
                          style: TextStyle(color: Colors.black, fontSize: 16, fontWeight: FontWeight.w700)),
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: 32),
            ]),
          ),
        ),
      ),
    );
  }
}
