import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/native_bridge.dart';
import '../services/sos_controller.dart';
import '../theme.dart';
import '../widgets/hold_button.dart';
import '../widgets/pin_dialog.dart';
import 'fake_call_screen.dart';
import 'history_screen.dart';
import 'safe_walk_screen.dart';
import 'settings_screen.dart';
import 'siren_screen.dart';
import 'stealth_screen.dart';
import 'test_mode_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.controller});
  final SosController controller;

  Future<void> _openSettings(BuildContext context) async {
    final s = controller.settings;
    final result = await askPin(context, pin: s.pin, title: 'PIN to open settings');
    if (!context.mounted) return;
    if (result == PinResult.wrong) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Wrong PIN')));
      return;
    }
    if (result != PinResult.ok) return;
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => SettingsScreen(controller: controller),
    ));
  }

  void _push(BuildContext context, Widget page) {
    HapticFeedback.selectionClick();
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final s = controller.settings;
    final contacts = s.validContacts.length;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GlowBackground(
        child: SafeArea(
          child: ListView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
            children: [
              Row(children: [
                const Text('FOX-HOUND',
                    style: TextStyle(
                        color: AppColors.textLow, fontSize: 11, letterSpacing: 3, fontWeight: FontWeight.w700)),
                const Spacer(),
                IconButton(
                  tooltip: 'Settings',
                  icon: const Icon(Icons.tune_rounded, color: AppColors.textMid),
                  onPressed: () => _openSettings(context),
                ),
              ]),
              const SizedBox(height: 12),
              if (controller.testMode) _TestModeBanner(controller: controller),
              const _ShieldBadge(),
              const SizedBox(height: 18),
              ShaderMask(
                shaderCallback: (b) => const LinearGradient(
                  colors: [AppColors.blush, AppColors.roseSoft, AppColors.rosePale],
                ).createShader(b),
                child: Text(
                  'Hi, ${s.displayName}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: 1),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                contacts == 0
                    ? 'No emergency contacts yet - add one in settings'
                    : '$contacts trusted contact${contacts == 1 ? '' : 's'} on standby',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: contacts == 0 ? AppColors.amber : AppColors.textMid.withValues(alpha: 0.7),
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 18),
              _statusPills(),
              const SizedBox(height: 10),
              Text(
                controller.voiceListening
                    ? 'Listening - say "${s.safeWord.trim()}" for instant SOS'
                    : (controller.voiceStatus ?? 'Voice codeword off - tap VOICE to enable'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: (controller.voiceListening ? AppColors.amber : AppColors.textLow).withValues(alpha: 0.85),
                  fontSize: 12,
                ),
              ),
              if (controller.safeWalkActive) ...[
                const SizedBox(height: 18),
                _SafeWalkCard(controller: controller),
              ],
              const SizedBox(height: 30),
              Center(child: _HoldSosButton(onTrigger: () => controller.fireSos('SOS button held'))),
              const SizedBox(height: 12),
              Text(
                'Hold for 2 seconds to send SOS',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textMid.withValues(alpha: 0.6), fontSize: 12, letterSpacing: 0.5),
              ),
              if (NativeBridge.isAndroid && s.volumeButtonTrigger) ...[
                const SizedBox(height: 4),
                Text(
                  'or press volume-down 3 times quickly',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textLow.withValues(alpha: 0.8), fontSize: 11),
                ),
              ],
              if (NativeBridge.isAndroid && s.powerButtonTrigger && controller.guardRunning) ...[
                const SizedBox(height: 2),
                Text(
                  'or press power 5 times - works even when locked',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textLow.withValues(alpha: 0.8), fontSize: 11),
                ),
              ],
              const SizedBox(height: 30),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.6,
                children: [
                  _ActionTile(
                    icon: Icons.directions_walk_rounded,
                    title: 'Safe Walk',
                    subtitle: controller.safeWalkActive ? 'In progress' : 'Timed check-in',
                    onTap: () => _push(context, SafeWalkScreen(controller: controller)),
                  ),
                  _ActionTile(
                    icon: Icons.campaign_rounded,
                    title: 'Loud siren',
                    subtitle: 'Alarm + flashlight',
                    onTap: () => _push(context, SirenScreen(controller: controller)),
                  ),
                  _ActionTile(
                    icon: Icons.dark_mode_rounded,
                    title: 'Stealth screen',
                    subtitle: 'Looks switched off',
                    onTap: () => _push(context, StealthScreen(controller: controller)),
                  ),
                  _ActionTile(
                    icon: Icons.phone_callback_rounded,
                    title: 'Fake call',
                    subtitle: 'Excuse to leave',
                    onTap: () => _push(context, const FakeCallScreen()),
                  ),
                  _ActionTile(
                    icon: Icons.history_rounded,
                    title: 'Incident log',
                    subtitle: 'Past alerts',
                    onTap: () => _push(context, const HistoryScreen()),
                  ),
                  _ActionTile(
                    icon: Icons.science_rounded,
                    title: 'Test mode',
                    subtitle: controller.testMode ? 'ON - nothing is sent' : 'Measure accuracy',
                    onTap: () => _push(context, TestModeScreen(controller: controller)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusPills() {
    final s = controller.settings;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        GlowPill(
          icon: Icons.sensors_rounded,
          label: s.motionDetection ? 'MOTION ON' : 'MOTION OFF',
          color: s.motionDetection ? AppColors.safe : AppColors.textLow,
          onTap: controller.toggleMotion,
        ),
        GlowPill(
          icon: controller.voiceListening ? Icons.record_voice_over_rounded : Icons.voice_over_off_rounded,
          label: controller.voiceListening ? 'VOICE ON' : 'VOICE OFF',
          color: controller.voiceListening ? AppColors.amber : AppColors.textLow,
          onTap: NativeBridge.isAndroid ? controller.toggleVoice : null,
        ),
        if (NativeBridge.isAndroid)
          GlowPill(
            icon: Icons.shield_moon_rounded,
            label: controller.guardRunning ? 'BACKGROUND ON' : 'FOREGROUND ONLY',
            color: controller.guardRunning ? AppColors.roseSoft : AppColors.textLow,
          ),
      ],
    );
  }
}

class _TestModeBanner extends StatelessWidget {
  const _TestModeBanner({required this.controller});
  final SosController controller;

  @override
  Widget build(BuildContext context) {
    final last = controller.lastTestEvent;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.amber.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.amber.withValues(alpha: 0.6)),
      ),
      child: Row(children: [
        const Icon(Icons.science_rounded, color: AppColors.amber, size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            last == null
                ? 'TEST MODE - triggers are logged, no alerts are sent'
                : 'TEST MODE - last: ${last.trigger}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.amber, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
      ]),
    );
  }
}

class _SafeWalkCard extends StatelessWidget {
  const _SafeWalkCard({required this.controller});
  final SosController controller;

  @override
  Widget build(BuildContext context) {
    final left = controller.safeWalkRemaining;
    final urgent = left <= const Duration(minutes: 2);
    final color = urgent ? AppColors.amber : AppColors.safe;
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Row(children: [
        Icon(Icons.directions_walk_rounded, color: color),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Safe Walk to ${controller.safeWalkDestination ?? ''}',
                style: const TextStyle(color: AppColors.textHi, fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text('${formatRemaining(left)} left to check in',
                style: TextStyle(color: color, fontSize: 12)),
          ]),
        ),
        TextButton(
          onPressed: () => checkInSafeWalk(context, controller),
          child: const Text("I've arrived"),
        ),
      ]),
    );
  }
}

class _ShieldBadge extends StatefulWidget {
  const _ShieldBadge();

  @override
  State<_ShieldBadge> createState() => _ShieldBadgeState();
}

class _ShieldBadgeState extends State<_ShieldBadge> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2800))..repeat(reverse: true);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final v = Curves.easeInOut.transform(_ctrl.value);
        return Center(
          child: Stack(alignment: Alignment.center, children: [
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.rose.withValues(alpha: 0.12 + v * 0.1)),
              ),
            ),
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.rose.withValues(alpha: 0.2 + v * 0.15), width: 1.5),
              ),
            ),
            Container(
              width: 82,
              height: 82,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [
                  AppColors.rose.withValues(alpha: 0.28 + v * 0.08),
                  AppColors.roseDeep.withValues(alpha: 0.35),
                  AppColors.bg2,
                ], stops: const [0.0, 0.5, 1.0]),
                border: Border.all(color: AppColors.roseSoft.withValues(alpha: 0.4 + v * 0.25), width: 1.5),
                boxShadow: [
                  BoxShadow(
                      color: AppColors.rose.withValues(alpha: 0.25 + v * 0.2), blurRadius: 32, spreadRadius: 4),
                ],
              ),
              child: const Icon(Icons.shield_rounded, color: AppColors.roseSoft, size: 40),
            ),
          ]),
        );
      },
    );
  }
}

class _HoldSosButton extends StatelessWidget {
  const _HoldSosButton({required this.onTrigger});
  final VoidCallback onTrigger;

  @override
  Widget build(BuildContext context) {
    return HoldDetector(
      onComplete: onTrigger,
      builder: (context, progress) => SizedBox(
        width: 156,
        height: 156,
        child: Stack(alignment: Alignment.center, children: [
          SizedBox(
            width: 156,
            height: 156,
            child: CircularProgressIndicator(
              value: progress,
              strokeWidth: 5,
              color: AppColors.danger,
              backgroundColor: AppColors.danger.withValues(alpha: 0.12),
            ),
          ),
          Container(
            width: 132,
            height: 132,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.lerp(AppColors.hotPink, AppColors.danger, progress)!,
                  AppColors.roseDeep,
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.danger.withValues(alpha: 0.25 + progress * 0.4),
                  blurRadius: 30 + progress * 30,
                  spreadRadius: 2 + progress * 8,
                ),
              ],
            ),
            child: const Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.sos_rounded, color: Colors.white, size: 46),
              SizedBox(height: 2),
              Text('HOLD', style: TextStyle(color: Colors.white70, fontSize: 11, letterSpacing: 3)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.04),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.glassBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, color: AppColors.roseSoft, size: 22),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title,
                    style: const TextStyle(color: AppColors.textHi, fontSize: 14, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(subtitle, style: const TextStyle(color: AppColors.textLow, fontSize: 11)),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
