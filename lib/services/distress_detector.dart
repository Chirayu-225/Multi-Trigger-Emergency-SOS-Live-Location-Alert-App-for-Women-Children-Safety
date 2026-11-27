import 'dart:math';

import '../models/app_settings.dart';

/// Detects falls and violent struggle from raw accelerometer samples.
///
/// Expects gravity-INCLUSIVE acceleration in m/s² (sensors_plus
/// `accelerometerEventStream`), so a phone at rest reads ~9.81.
///
/// * Fall   = free-fall (|a| well below 1 g) for a short time, followed by a hard impact.
/// * Struggle = several separate violent spikes inside a short window.
///
/// Thresholds scale with [sensitivity]. Pass `nowMs` in tests for deterministic timing.
class DistressDetector {
  DistressDetector({required this.onDistress, this.sensitivity = Sensitivity.medium});

  final void Function(String reason) onDistress;
  Sensitivity sensitivity;

  // Base thresholds (medium sensitivity), m/s².
  static const double _baseSpike = 24.0; // ~2.4 g
  static const double _baseDelta = 13.0; // sudden change between samples
  static const double _baseImpact = 21.0; // ~2.1 g
  static const double freeFallThreshold = 3.0; // ~0.3 g
  static const int freeFallMinMs = 150; // ~11 cm drop at minimum
  static const int impactWindowMs = 1000;
  static const int spikeWindowMs = 2000;
  static const int spikeMinGapMs = 150; // one bump = one spike, not five samples
  static const int spikesRequired = 3;
  static const int cooldownMs = 5000;

  double get _scale => switch (sensitivity) {
        Sensitivity.low => 1.3,
        Sensitivity.medium => 1.0,
        Sensitivity.high => 0.8,
      };

  double _prevMag = 9.81;
  final List<int> _spikes = [];
  int _lastSpike = 0;
  int? _freeFallStart;
  int? _freeFallEnd;
  int _lastAlert = -cooldownMs;
  bool _armed = true;

  /// Re-arm after the user has handled an alert.
  void reset() {
    _armed = true;
    _spikes.clear();
    _freeFallStart = null;
    _freeFallEnd = null;
    _prevMag = 9.81;
  }

  void processSample(double x, double y, double z, {int? nowMs}) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final mag = sqrt(x * x + y * y + z * z);
    final delta = (mag - _prevMag).abs();
    _prevMag = mag;

    if (!_armed || now - _lastAlert < cooldownMs) return;

    // ── Fall: free-fall phase then impact
    if (mag < freeFallThreshold) {
      _freeFallStart ??= now;
      _freeFallEnd = now;
    } else if (_freeFallStart != null) {
      final fallDuration = (_freeFallEnd ?? now) - _freeFallStart!;
      final sinceFall = now - (_freeFallEnd ?? now);
      if (fallDuration >= freeFallMinMs && mag > _baseImpact * _scale) {
        _fire('Fall detected', now);
        return;
      }
      if (sinceFall > impactWindowMs || (fallDuration < freeFallMinMs && sinceFall > 200)) {
        _freeFallStart = null;
        _freeFallEnd = null;
      }
    }

    // ── Struggle: repeated violent spikes
    if (mag > _baseSpike * _scale || delta > _baseDelta * _scale) {
      if (now - _lastSpike >= spikeMinGapMs) {
        _spikes.add(now);
        _lastSpike = now;
      }
    }
    _spikes.removeWhere((t) => now - t > spikeWindowMs);
    if (_spikes.length >= spikesRequired) {
      _fire('Violent movement detected', now);
    }
  }

  void _fire(String reason, int now) {
    _armed = false;
    _lastAlert = now;
    _spikes.clear();
    _freeFallStart = null;
    _freeFallEnd = null;
    onDistress(reason);
  }
}
