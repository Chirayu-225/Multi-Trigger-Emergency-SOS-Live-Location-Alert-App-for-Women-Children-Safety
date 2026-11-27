import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/sos_controller.dart';
import '../widgets/hold_button.dart';

/// Pure-black screen that looks like the phone is off or asleep.
///
/// * Hold anywhere for 2 seconds  -> silent SOS (screen stays black)
/// * Double-tap                   -> exit
/// Detection keeps running underneath; a fall still shows the check-in.
class StealthScreen extends StatefulWidget {
  const StealthScreen({super.key, required this.controller});
  final SosController controller;

  @override
  State<StealthScreen> createState() => _StealthScreenState();
}

class _StealthScreenState extends State<StealthScreen> {
  bool _showHint = true;
  bool _sent = false;
  Timer? _hintTimer;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _hintTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _showHint = false);
    });
  }

  @override
  void dispose() {
    _hintTimer?.cancel();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _silentSos() {
    if (_sent) return;
    setState(() => _sent = true);
    widget.controller.fireSos('Silent SOS from stealth screen', reveal: false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: () => Navigator.of(context).maybePop(),
        child: HoldDetector(
          duration: const Duration(seconds: 2),
          onComplete: _silentSos,
          builder: (context, progress) => SizedBox.expand(
            child: Stack(children: [
              // Nearly invisible progress hint (5% opacity) for the user only.
              Positioned(
                right: 18,
                bottom: 18,
                child: Opacity(
                  opacity: 0.05 + progress * 0.10,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _sent ? Colors.green : Colors.white,
                    ),
                  ),
                ),
              ),
              Center(
                child: AnimatedOpacity(
                  opacity: _showHint ? 0.35 : 0,
                  duration: const Duration(milliseconds: 600),
                  child: const Text(
                    'Hold 2s anywhere = silent SOS\nDouble-tap = exit',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 13, height: 1.5),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
