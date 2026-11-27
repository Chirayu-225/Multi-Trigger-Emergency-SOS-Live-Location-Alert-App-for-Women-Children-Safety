import 'dart:math';

import 'package:flutter/material.dart';

/// Colour palette (kept from the original design).
class AppColors {
  AppColors._();

  static const bg0 = Color(0xFF0D0509);
  static const bg1 = Color(0xFF1A0812);
  static const bg2 = Color(0xFF260C1A);
  static const rose = Color(0xFFE91E8C);
  static const roseSoft = Color(0xFFFF6EB4);
  static const rosePale = Color(0xFFFFB3D9);
  static const roseDeep = Color(0xFFAD1457);
  static const hotPink = Color(0xFFFF2D78);
  static const blush = Color(0xFFFFD6E8);
  static const glass = Color(0x1AFF6EB4);
  static const glassBorder = Color(0x33FF6EB4);
  static const textHi = Color(0xFFFFF0F5);
  static const textMid = Color(0xFFE8AECB);
  static const textLow = Color(0xFF9E6080);
  static const safe = Color(0xFF00E676);
  static const danger = Color(0xFFFF1744);
  static const amber = Color(0xFFFFAB40);
}

ThemeData buildAppTheme() {
  final base = ThemeData.dark(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.bg0,
    colorScheme: base.colorScheme.copyWith(
      primary: AppColors.rose,
      secondary: AppColors.roseSoft,
      surface: AppColors.bg1,
      error: AppColors.danger,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      foregroundColor: AppColors.textHi,
      centerTitle: false,
    ),
    dialogTheme: const DialogThemeData(backgroundColor: AppColors.bg2),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? AppColors.roseSoft : AppColors.textLow,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? AppColors.rose.withValues(alpha: 0.45)
            : Colors.white.withValues(alpha: 0.08),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.05),
      isDense: true,
      hintStyle: TextStyle(color: AppColors.textLow.withValues(alpha: 0.6), fontSize: 13),
      labelStyle: const TextStyle(color: AppColors.textMid, fontSize: 13),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: AppColors.glassBorder.withValues(alpha: 0.6)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.rose, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.danger, width: 1.5),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: AppColors.bg2,
      contentTextStyle: TextStyle(color: AppColors.textHi),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

// ─────────────────────────────────────────────────────────────
// Animated rose background with drifting orbs
// ─────────────────────────────────────────────────────────────

class _Orb {
  final double x, y, r, opacity, speed, phase;
  const _Orb(this.x, this.y, this.r, this.opacity, this.speed, this.phase);
}

final List<_Orb> _orbs = () {
  final rng = Random(42);
  return List.generate(
    7,
    (_) => _Orb(
      rng.nextDouble(),
      rng.nextDouble(),
      rng.nextDouble() * 80 + 40,
      rng.nextDouble() * 0.07 + 0.03,
      rng.nextDouble() * 0.4 + 0.2,
      rng.nextDouble() * pi * 2,
    ),
  );
}();

class _OrbPainter extends CustomPainter {
  _OrbPainter(this.tick);
  final double tick;

  @override
  void paint(Canvas canvas, Size size) {
    for (final orb in _orbs) {
      final dy = sin(tick * orb.speed + orb.phase) * 18;
      final dx = cos(tick * orb.speed * 0.7 + orb.phase) * 10;
      final center = Offset(orb.x * size.width + dx, orb.y * size.height + dy);
      final paint = Paint()
        ..shader = RadialGradient(colors: [
          AppColors.rose.withValues(alpha: orb.opacity),
          AppColors.roseSoft.withValues(alpha: orb.opacity * 0.4),
          Colors.transparent,
        ]).createShader(Rect.fromCircle(center: center, radius: orb.r));
      canvas.drawCircle(center, orb.r, paint);
    }
  }

  @override
  bool shouldRepaint(_OrbPainter old) => old.tick != tick;
}

class GlowBackground extends StatefulWidget {
  const GlowBackground({super.key, required this.child});
  final Widget child;

  @override
  State<GlowBackground> createState() => _GlowBackgroundState();
}

class _GlowBackgroundState extends State<GlowBackground> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl =
      AnimationController(vsync: this, duration: const Duration(seconds: 12))..repeat();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      const Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.bg0, AppColors.bg1, AppColors.bg2, AppColors.bg1],
              stops: [0.0, 0.35, 0.7, 1.0],
            ),
          ),
        ),
      ),
      Positioned.fill(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (context, child) => CustomPaint(painter: _OrbPainter(_ctrl.value * 2 * pi)),
          ),
        ),
      ),
      Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(-0.6, -0.7),
              radius: 1.2,
              colors: [AppColors.roseDeep.withValues(alpha: 0.18), Colors.transparent],
            ),
          ),
        ),
      ),
      Positioned.fill(child: widget.child),
    ]);
  }
}

// ─────────────────────────────────────────────────────────────
// Small shared widgets
// ─────────────────────────────────────────────────────────────

class GlassCard extends StatelessWidget {
  const GlassCard({super.key, required this.child, this.padding = const EdgeInsets.all(20)});
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: Colors.white.withValues(alpha: 0.04),
        border: Border.all(color: AppColors.glassBorder),
        boxShadow: [
          BoxShadow(color: AppColors.rose.withValues(alpha: 0.06), blurRadius: 24, spreadRadius: -4),
        ],
      ),
      child: child,
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Container(
        width: 3,
        height: 14,
        decoration: BoxDecoration(color: AppColors.rose, borderRadius: BorderRadius.circular(2)),
      ),
      const SizedBox(width: 10),
      Text(
        text.toUpperCase(),
        style: const TextStyle(
          color: AppColors.textMid,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 2.0,
        ),
      ),
    ]);
  }
}

class GlowPill extends StatelessWidget {
  const GlowPill({super.key, required this.icon, required this.label, required this.color, this.onTap});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.5),
          ),
        ]),
      ),
    );
  }
}

class OutlineAction extends StatelessWidget {
  const OutlineAction({super.key, required this.label, required this.color, required this.onTap, this.icon});
  final String label;
  final Color color;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(30),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: color.withValues(alpha: 0.4), width: 1.5),
            color: color.withValues(alpha: 0.08),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 8),
            ],
            Text(
              label,
              style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 1),
            ),
          ]),
        ),
      ),
    );
  }
}
