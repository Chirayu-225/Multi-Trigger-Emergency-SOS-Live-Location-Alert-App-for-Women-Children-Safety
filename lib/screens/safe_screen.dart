import 'dart:async';

import 'package:flutter/material.dart';

import '../services/sos_controller.dart';
import '../theme.dart';

class SafeScreen extends StatefulWidget {
  const SafeScreen({super.key, required this.controller});
  final SosController controller;

  @override
  State<SafeScreen> createState() => _SafeScreenState();
}

class _SafeScreenState extends State<SafeScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..forward();
  late final Animation<double> _scale = CurvedAnimation(parent: _ctrl, curve: Curves.elasticOut);
  late final Animation<double> _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);

  // Protection is paused on this screen, so resume automatically.
  Timer? _autoResume;

  @override
  void initState() {
    super.initState();
    _autoResume = Timer(const Duration(seconds: 8), () {
      if (mounted && widget.controller.phase == Phase.safe) widget.controller.backToIdle();
    });
  }

  @override
  void dispose() {
    _autoResume?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg0,
      body: Stack(children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                radius: 0.9,
                colors: [AppColors.safe.withValues(alpha: 0.10), Colors.transparent],
              ),
            ),
          ),
        ),
        FadeTransition(
          opacity: _fade,
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              ScaleTransition(
                scale: _scale,
                child: Container(
                  width: 110,
                  height: 110,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.safe.withValues(alpha: 0.12),
                    border: Border.all(color: AppColors.safe.withValues(alpha: 0.5), width: 2),
                    boxShadow: [
                      BoxShadow(color: AppColors.safe.withValues(alpha: 0.3), blurRadius: 40, spreadRadius: 4),
                    ],
                  ),
                  child: const Icon(Icons.check_rounded, color: AppColors.safe, size: 56),
                ),
              ),
              const SizedBox(height: 32),
              const Text('YOU ARE SAFE',
                  style: TextStyle(
                      color: AppColors.safe, fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: 3)),
              const SizedBox(height: 10),
              Text('Alert cancelled. Nothing was sent.\nProtection resumes automatically.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textMid.withValues(alpha: 0.6), fontSize: 14)),
              const SizedBox(height: 48),
              OutlineAction(
                label: 'Resume protection',
                color: AppColors.safe,
                onTap: widget.controller.backToIdle,
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
