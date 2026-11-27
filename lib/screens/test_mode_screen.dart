import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/test_log.dart';
import '../services/sos_controller.dart';
import '../theme.dart';

/// Collects real numbers for the pitch without alerting anyone:
///  * Drop test  -> detection rate
///  * Daily use  -> false alarms per hour
class TestModeScreen extends StatelessWidget {
  const TestModeScreen({super.key, required this.controller});
  final SosController controller;

  String _fmtDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    return h > 0 ? '${h}h ${m}m' : '${m}m';
  }

  String _t(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const Text('Test mode')),
      body: GlowBackground(
        child: SafeArea(
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              final c = controller;
              final log = c.testLog;
              final drop = log.session == TestSessionType.drop;
              final rate = log.detectionRate;
              return ListView(padding: const EdgeInsets.all(20), children: [
                GlassCard(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: c.testMode,
                    onChanged: c.setTestMode,
                    title: const Text('Test mode',
                        style: TextStyle(color: AppColors.textHi, fontSize: 16, fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      c.testMode
                          ? 'ON - triggers are only logged. No SMS, calls or countdowns.'
                          : 'OFF - the app behaves normally.',
                      style: TextStyle(color: c.testMode ? AppColors.amber : AppColors.textLow, fontSize: 12),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SegmentedButton<TestSessionType>(
                  segments: const [
                    ButtonSegment(value: TestSessionType.drop, label: Text('Drop test'), icon: Icon(Icons.vertical_align_bottom)),
                    ButtonSegment(value: TestSessionType.daily, label: Text('Daily use'), icon: Icon(Icons.directions_walk)),
                  ],
                  selected: {log.session},
                  onSelectionChanged: (v) => c.startTestSession(v.first),
                ),
                const SizedBox(height: 8),
                Text(
                  drop
                      ? 'Drop the phone onto a bed, sofa or floor, then tap "+1 drop". Repeat 20-30 times.'
                      : 'Carry the phone normally (walk, stairs, bus, auto). Every motion alert logged here is a false alarm.',
                  style: const TextStyle(color: AppColors.textLow, fontSize: 12),
                ),
                const SizedBox(height: 16),
                GlassCard(
                  child: drop
                      ? Row(children: [
                          _Stat(label: 'Drops done', value: '${log.dropsDone}'),
                          _Stat(label: 'Falls detected', value: '${log.fallsDetected}'),
                          _Stat(
                            label: 'Detection rate',
                            value: rate == null ? '-' : '${(rate * 100).round()}%',
                            highlight: true,
                          ),
                        ])
                      : Row(children: [
                          _Stat(label: 'Time carried', value: _fmtDuration(log.elapsed)),
                          _Stat(label: 'False alarms', value: '${log.motionAlerts}'),
                          _Stat(
                            label: 'Per hour',
                            value: log.falseAlarmsPerHour.toStringAsFixed(1),
                            highlight: true,
                          ),
                        ]),
                ),
                if (drop) ...[
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.rose,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: c.addTestDrop,
                    icon: const Icon(Icons.add),
                    label: const Text('+1 drop'),
                  ),
                ],
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => c.startTestSession(log.session),
                      icon: const Icon(Icons.restart_alt_rounded, size: 18),
                      label: const Text('New session'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: log.toCsv()));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Log copied as CSV - paste it into a sheet')),
                          );
                        }
                      },
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text('Copy CSV'),
                    ),
                  ),
                ]),
                const SizedBox(height: 20),
                const SectionLabel('Logged triggers'),
                const SizedBox(height: 8),
                if (log.events.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('Nothing yet.', style: TextStyle(color: AppColors.textLow)),
                  ),
                for (final e in log.events.reversed.take(50))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      Icon(e.isMotion ? Icons.sensors_rounded : Icons.touch_app_rounded,
                          size: 16, color: e.isMotion ? AppColors.amber : AppColors.textMid),
                      const SizedBox(width: 8),
                      Text(_t(e.time), style: const TextStyle(color: AppColors.textLow, fontSize: 12)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(e.trigger,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: AppColors.textHi, fontSize: 13)),
                      ),
                    ]),
                  ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: c.clearTestLog,
                  child: const Text('Clear all test data', style: TextStyle(color: AppColors.textLow)),
                ),
              ]);
            },
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.highlight = false});
  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(children: [
        Text(value,
            style: TextStyle(
              color: highlight ? AppColors.safe : AppColors.textHi,
              fontSize: 26,
              fontWeight: FontWeight.w700,
            )),
        const SizedBox(height: 4),
        Text(label, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textLow, fontSize: 11)),
      ]),
    );
  }
}
