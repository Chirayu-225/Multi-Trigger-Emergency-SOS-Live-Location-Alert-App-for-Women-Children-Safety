import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// Records a short audio clip to app storage when an SOS fires.
class EvidenceRecorder {
  AudioRecorder? _recorder;
  Timer? _stopTimer;

  bool get isRecording => _recorder != null;

  /// Starts recording and returns the file path, or null if unavailable.
  Future<String?> start(Duration duration) async {
    if (_recorder != null) return null;
    final recorder = AudioRecorder();
    try {
      if (!await recorder.hasPermission()) {
        await recorder.dispose();
        return null;
      }
      final dir = await getApplicationDocumentsDirectory();
      final path = '${dir.path}/evidence_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc, numChannels: 1, bitRate: 64000),
        path: path,
      );
      _recorder = recorder;
      _stopTimer = Timer(duration, stop);
      return path;
    } catch (e) {
      debugPrint('Evidence recording failed: $e');
      try {
        await recorder.dispose();
      } catch (_) {/* best effort */}
      return null;
    }
  }

  Future<void> stop() async {
    _stopTimer?.cancel();
    _stopTimer = null;
    final r = _recorder;
    _recorder = null;
    if (r == null) return;
    try {
      await r.stop();
    } catch (_) {/* best effort */}
    try {
      await r.dispose();
    } catch (_) {/* best effort */}
  }
}
