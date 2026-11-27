import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/incident.dart';
import '../theme.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late Future<List<Incident>> _future = IncidentStore.load();

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear incident log?', style: TextStyle(color: AppColors.textHi, fontSize: 18)),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Clear')),
        ],
      ),
    );
    if (ok != true) return;
    await IncidentStore.clear();
    if (!mounted) return;
    setState(() => _future = IncidentStore.load());
  }

  String _fmt(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(t.day)}/${two(t.month)}/${t.year}  ${two(t.hour)}:${two(t.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Incident log'),
        actions: [
          IconButton(onPressed: _clear, icon: const Icon(Icons.delete_sweep_rounded), tooltip: 'Clear'),
        ],
      ),
      body: GlowBackground(
        child: SafeArea(
          child: FutureBuilder<List<Incident>>(
            future: _future,
            builder: (context, snap) {
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final items = snap.data!;
              if (items.isEmpty) {
                return const Center(
                  child: Text('No incidents yet.', style: TextStyle(color: AppColors.textLow)),
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                separatorBuilder: (context, index) => const SizedBox(height: 10),
                itemBuilder: (context, i) => _tile(items[i]),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _tile(Incident inc) {
    final sos = inc.outcome.startsWith('SOS') || inc.outcome.startsWith('Resolved') || inc.outcome.startsWith('Duress');
    final color = sos ? AppColors.danger : AppColors.safe;
    final details = <String>[
      if (inc.smsSent > 0) 'SMS x${inc.smsSent}',
      if (inc.liveUpdates > 0) '${inc.liveUpdates} live updates',
      if (inc.emailSent) 'email',
      if (inc.callPlaced) 'call',
      if (inc.recordingPath != null) 'audio saved',
    ];
    return GlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(sos ? Icons.warning_amber_rounded : Icons.check_circle_outline_rounded, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(inc.trigger,
                style: const TextStyle(color: AppColors.textHi, fontSize: 14, fontWeight: FontWeight.w600)),
          ),
          Text(_fmt(inc.time), style: const TextStyle(color: AppColors.textLow, fontSize: 11)),
        ]),
        const SizedBox(height: 6),
        Text(inc.outcome, style: TextStyle(color: color.withValues(alpha: 0.85), fontSize: 12)),
        for (final ack in inc.acknowledgedBy)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Reply: $ack', style: const TextStyle(color: AppColors.safe, fontSize: 12)),
          ),
        if (details.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(details.join('  ·  '), style: const TextStyle(color: AppColors.textMid, fontSize: 12)),
        ],
        if (inc.mapsUrl != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: AppColors.roseSoft),
              onPressed: () => launchUrl(Uri.parse(inc.mapsUrl!), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.map_rounded, size: 16),
              label: const Text('Open location'),
            ),
          ),
      ]),
    );
  }
}
