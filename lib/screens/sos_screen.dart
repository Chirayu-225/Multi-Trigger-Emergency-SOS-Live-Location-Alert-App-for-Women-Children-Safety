import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/location_service.dart';
import '../services/native_bridge.dart';
import '../services/places_service.dart';
import '../services/sos_controller.dart';
import '../theme.dart';
import '../widgets/pin_dialog.dart';
import 'siren_screen.dart';

class SosScreen extends StatefulWidget {
  const SosScreen({super.key, required this.controller});
  final SosController controller;

  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);

  SosController get c => widget.controller;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _imSafe() async {
    final s = c.settings;
    if (s.pin.isEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Mark yourself safe?', style: TextStyle(color: AppColors.textHi, fontSize: 18)),
          content: const Text(
            'Live tracking stops and your contacts get an "I am safe" message.',
            style: TextStyle(color: AppColors.textMid),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text("I'm safe")),
          ],
        ),
      );
      if (ok == true) await c.resolveSos();
      return;
    }
    final result = await askPin(
      context,
      pin: s.pin,
      duressPin: s.duressPin,
      allowDuress: true,
      title: 'Enter PIN to stop SOS',
    );
    if (!mounted) return;
    switch (result) {
      case PinResult.ok:
        await c.resolveSos();
        break;
      case PinResult.duress:
        await c.resolveSos(duress: true);
        break;
      case PinResult.wrong:
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Wrong PIN')));
        break;
      case PinResult.cancelled:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pos = c.lastPosition;
    final primary = c.settings.primaryContact;
    return Scaffold(
      backgroundColor: const Color(0xFF0D0003),
      body: Stack(children: [
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (context, _) => DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.5),
                  radius: 0.9 + _ctrl.value * 0.2,
                  colors: [AppColors.danger.withValues(alpha: 0.16), Colors.transparent],
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
            children: [
              Center(
                child: AnimatedBuilder(
                  animation: _ctrl,
                  builder: (context, _) => Transform.scale(
                    scale: 0.92 + _ctrl.value * 0.14,
                    child: Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.danger.withValues(alpha: 0.12),
                        border: Border.all(color: AppColors.danger.withValues(alpha: 0.6), width: 2),
                        boxShadow: [
                          BoxShadow(
                              color: AppColors.danger.withValues(alpha: 0.35), blurRadius: 40, spreadRadius: 4),
                        ],
                      ),
                      child: const Icon(Icons.warning_amber_rounded, color: AppColors.danger, size: 50),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              const Text('SOS ACTIVE',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: AppColors.danger, fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: 3)),
              const SizedBox(height: 6),
              Text(c.triggerReason,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textMid.withValues(alpha: 0.7), fontSize: 13)),
              const SizedBox(height: 24),
              _AckPanel(acks: c.acks, waiting: NativeBridge.isAndroid && c.settings.phoneNumbers.isNotEmpty),
              GlassCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Column(
                  children: c.steps.values.map((step) => _StepRow(step: step)).toList(),
                ),
              ),
              if (pos != null) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textMid,
                    side: const BorderSide(color: AppColors.glassBorder),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: () => launchUrl(Uri.parse(LocationService.mapsLink(pos)),
                      mode: LaunchMode.externalApplication),
                  icon: const Icon(Icons.map_rounded, size: 18),
                  label: const Text('View shared location'),
                ),
              ],
              if (c.nearbyHelp?.police != null)
                _NearbyButton(icon: Icons.local_police_rounded, label: 'Police', place: c.nearbyHelp!.police!),
              if (c.nearbyHelp?.hospital != null)
                _NearbyButton(icon: Icons.local_hospital_rounded, label: 'Hospital', place: c.nearbyHelp!.hospital!),
              const SizedBox(height: 28),
              if (primary != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.danger,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: c.callPrimary,
                    icon: const Icon(Icons.call_rounded),
                    label: Text('Call ${primary.name.isEmpty ? primary.phone : primary.name}'),
                  ),
                ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.amber,
                  side: BorderSide(color: AppColors.amber.withValues(alpha: 0.6)),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => SirenScreen(controller: c)),
                ),
                icon: const Icon(Icons.campaign_rounded),
                label: const Text('Sound loud siren'),
              ),
              // No "Call police" button by design: the victim usually can't talk,
              // so contacts (who have her live location) brief 112 instead.
              const SizedBox(height: 12),
              Center(child: OutlineAction(label: "I'm safe now", color: AppColors.safe, onTap: _imSafe)),
            ],
          ),
        ),
      ]),
    );
  }
}

/// Directions to the nearest police station / hospital, in case she can get there.
class _NearbyButton extends StatelessWidget {
  const _NearbyButton({required this.icon, required this.label, required this.place});
  final IconData icon;
  final String label;
  final NearbyPlace place;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textMid,
          side: const BorderSide(color: AppColors.glassBorder),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
          alignment: Alignment.centerLeft,
        ),
        onPressed: () => launchUrl(Uri.parse(place.directionsLink), mode: LaunchMode.externalApplication),
        icon: Icon(icon, size: 18),
        label: Text(
          '$label: ${place.name} - ${place.distanceText}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

/// Shows replies from contacts ("help is coming") as soon as they arrive.
class _AckPanel extends StatelessWidget {
  const _AckPanel({required this.acks, required this.waiting});
  final List<ContactAck> acks;
  final bool waiting;

  String _t(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    if (acks.isEmpty) {
      if (!waiting) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(strokeWidth: 1.5, color: AppColors.textLow.withValues(alpha: 0.8)),
          ),
          const SizedBox(width: 8),
          const Text('Waiting for a contact to reply...', style: TextStyle(color: AppColors.textLow, fontSize: 12)),
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.safe.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.safe.withValues(alpha: 0.5)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.mark_chat_read_rounded, color: AppColors.safe, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${acks.first.name} has seen your alert',
                style: const TextStyle(color: AppColors.safe, fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          for (final a in acks.take(3))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '${a.name} (${_t(a.time)}): "${a.body.isEmpty ? '(empty reply)' : a.body}"',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.textHi, fontSize: 13),
              ),
            ),
        ]),
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.step});
  final SosStep step;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color) = switch (step.status) {
      StepStatus.pending => (Icons.radio_button_unchecked, AppColors.textLow),
      StepStatus.running => (Icons.autorenew_rounded, AppColors.amber),
      StepStatus.done => (Icons.check_circle_rounded, AppColors.safe),
      StepStatus.failed => (Icons.error_rounded, AppColors.danger),
      StepStatus.skipped => (Icons.remove_circle_outline_rounded, AppColors.textLow),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        step.status == StepStatus.running
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.amber),
              )
            : Icon(icon, size: 18, color: color),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(step.label,
                style: const TextStyle(color: AppColors.textHi, fontSize: 14, fontWeight: FontWeight.w500)),
            if (step.detail != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(step.detail!, style: TextStyle(color: color.withValues(alpha: 0.85), fontSize: 12)),
              ),
          ]),
        ),
      ]),
    );
  }
}
