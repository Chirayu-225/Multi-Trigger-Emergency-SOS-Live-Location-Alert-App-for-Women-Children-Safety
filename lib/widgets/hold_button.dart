import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Calls [onComplete] only after the pointer has been held for [duration].
/// Exposes progress (0..1) to [builder] so the UI can show a filling ring.
/// Holding (instead of tapping) prevents pocket presses and accidental SOS.
class HoldDetector extends StatefulWidget {
  const HoldDetector({
    super.key,
    required this.onComplete,
    required this.builder,
    this.duration = const Duration(seconds: 2),
  });

  final VoidCallback onComplete;
  final Duration duration;
  final Widget Function(BuildContext context, double progress) builder;

  @override
  State<HoldDetector> createState() => _HoldDetectorState();
}

class _HoldDetectorState extends State<HoldDetector> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(vsync: this, duration: widget.duration)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        HapticFeedback.heavyImpact();
        widget.onComplete();
        if (mounted) _ctrl.value = 0;
      }
    });

  void _down(PointerDownEvent _) {
    HapticFeedback.selectionClick();
    _ctrl.forward(from: 0);
  }

  void _up() {
    if (_ctrl.isAnimating) _ctrl.reverse();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerUp: (_) => _up(),
      onPointerCancel: (_) => _up(),
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) => widget.builder(context, _ctrl.value),
      ),
    );
  }
}
