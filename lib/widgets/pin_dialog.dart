import 'package:flutter/material.dart';

import '../theme.dart';

enum PinResult { ok, duress, wrong, cancelled }

/// Asks for the PIN. Returns [PinResult.ok] immediately when no PIN is set.
/// The duress PIN is accepted and reported as [PinResult.duress] only when
/// [allowDuress] is true (e.g. on the SOS screen, not for opening Settings).
Future<PinResult> askPin(
  BuildContext context, {
  required String pin,
  String duressPin = '',
  bool allowDuress = false,
  String title = 'Enter PIN',
}) async {
  if (pin.isEmpty) return PinResult.ok;
  final ctrl = TextEditingController();
  final entered = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: const TextStyle(color: AppColors.textHi, fontSize: 18)),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        obscureText: true,
        keyboardType: TextInputType.number,
        maxLength: 6,
        style: const TextStyle(color: AppColors.textHi, letterSpacing: 6, fontSize: 20),
        decoration: const InputDecoration(hintText: 'PIN', counterText: ''),
        onSubmitted: (v) => Navigator.of(ctx).pop(v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.of(ctx).pop(ctrl.text), child: const Text('OK')),
      ],
    ),
  );
  if (entered == null) return PinResult.cancelled;
  if (entered == pin) return PinResult.ok;
  if (allowDuress && duressPin.isNotEmpty && entered == duressPin) return PinResult.duress;
  return PinResult.wrong;
}
