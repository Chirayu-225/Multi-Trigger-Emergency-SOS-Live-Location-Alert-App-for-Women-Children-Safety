import 'dart:math';

import 'package:flutter/material.dart';

import '../config.dart';
import '../services/sos_controller.dart';
import '../theme.dart';

/// Disguised check-in shown after a fall/struggle is detected.
///
/// The two buttons carry the user's own decoy labels (e.g. "Call Mom" = I'm
/// safe, "Order Pizza" = send SOS now), so an attacker looking at the screen
/// can't tell which one cancels the alert.
class CountdownScreen extends StatelessWidget {
  const CountdownScreen({super.key, required this.controller});
  final SosController controller;

  @override
  Widget build(BuildContext context) {
    final s = controller.settings;
    final total = max(s.countdownSeconds, controller.secondsLeft).toDouble();
    final fraction = (controller.secondsLeft / total).clamp(0.0, 1.0);
    final ringColor = Color.lerp(AppColors.danger, AppColors.rose, fraction)!;
    final safeLabel = s.safeLabel.trim().isEmpty ? 'Call Mom' : s.safeLabel.trim();
    final unsafeLabel = s.unsafeLabel.trim().isEmpty ? 'Order Pizza' : s.unsafeLabel.trim();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GlowBackground(
        child: SafeArea(
          child: Column(children: [
            const SizedBox(height: 32),
            Text('REMINDER',
                style: TextStyle(
                  color: AppColors.roseSoft.withValues(alpha: 0.6),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 3,
                )),
            const SizedBox(height: 6),
            const Text('Pick one',
                style: TextStyle(color: AppColors.textHi, fontSize: 22, fontWeight: FontWeight.w300)),
            const Spacer(),
            _TimerRing(seconds: controller.secondsLeft, fraction: fraction, color: ringColor),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(children: [
                _BigButton(
                  label: safeLabel,
                  colors: const [Color(0xFFB5587A), Color(0xFF8C3A5C)],
                  onTap: controller.markSafe,
                ),
                const SizedBox(height: 12),
                _BigButton(
                  label: unsafeLabel,
                  colors: const [Color(0xFF9C4A6A), Color(0xFF7A2E50)],
                  onTap: () => controller.fireSos(controller.triggerReason),
                ),
                const SizedBox(height: 18),
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 250),
                  opacity: controller.canExtend ? 1 : 0.3,
                  child: TextButton.icon(
                    onPressed: controller.canExtend ? controller.extendCountdown : null,
                    icon: Icon(controller.canExtend ? Icons.add : Icons.block, size: 14, color: AppColors.textLow),
                    label: Text(
                      controller.canExtend ? '+10 seconds' : 'Max ${AppConfig.maxCountdownSeconds}s reached',
                      style: const TextStyle(color: AppColors.textLow, fontSize: 12),
                    ),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 32),
          ]),
        ),
      ),
    );
  }
}

class _BigButton extends StatelessWidget {
  const _BigButton({required this.label, required this.colors, required this.onTap});
  final String label;
  final List<Color> colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        height: 64,
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(color: AppColors.rose.withValues(alpha: 0.2), blurRadius: 16, offset: const Offset(0, 4)),
          ],
        ),
        child: Center(
          child: Text(label,
              style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }
}

class _TimerRing extends StatelessWidget {
  const _TimerRing({required this.seconds, required this.fraction, required this.color});
  final int seconds;
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 200,
      height: 200,
      child: Stack(alignment: Alignment.center, children: [
        CustomPaint(size: const Size(200, 200), painter: _RingPainter(fraction: fraction, color: color)),
        Column(mainAxisSize: MainAxisSize.min, children: [
          ShaderMask(
            shaderCallback: (b) => LinearGradient(
              colors: [color, Colors.white],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ).createShader(b),
            child: Text('$seconds',
                style: const TextStyle(
                    color: Colors.white, fontSize: 76, fontWeight: FontWeight.w200, height: 1, letterSpacing: -2)),
          ),
          Text('seconds',
              style: TextStyle(color: AppColors.textLow.withValues(alpha: 0.7), fontSize: 11, letterSpacing: 2)),
        ]),
      ]),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.fraction, required this.color});
  final double fraction;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 10;
    const strokeW = 5.0;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = color.withValues(alpha: 0.12)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW,
    );
    final sweep = 2 * pi * fraction;
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawArc(
      rect,
      -pi / 2,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          startAngle: 0,
          endAngle: max(sweep, 0.01),
          transform: const GradientRotation(-pi / 2),
          colors: [color.withValues(alpha: 0.4), color],
        ).createShader(rect),
    );
    if (fraction > 0.02) {
      final angle = -pi / 2 + sweep;
      final dot = Offset(center.dx + radius * cos(angle), center.dy + radius * sin(angle));
      canvas.drawCircle(dot, 5, Paint()..color = color);
      canvas.drawCircle(
        dot,
        5,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.4)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.fraction != fraction || old.color != color;
}
