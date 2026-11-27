import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'config.dart';
import 'models/app_settings.dart';
import 'screens/countdown_screen.dart';
import 'screens/home_screen.dart';
import 'screens/safe_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/sos_screen.dart';
import 'services/native_bridge.dart';
import 'services/sos_controller.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
  ));
  final settings = await AppSettings.load();
  runApp(FoxHoundApp(settings: settings));
}

class FoxHoundApp extends StatefulWidget {
  const FoxHoundApp({super.key, required this.settings});
  final AppSettings settings;

  @override
  State<FoxHoundApp> createState() => _FoxHoundAppState();
}

class _FoxHoundAppState extends State<FoxHoundApp> {
  late final SosController _controller = SosController(widget.settings);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      navigatorKey: _controller.navigatorKey,
      home: HomeShell(controller: _controller),
    );
  }
}

/// Root screen: switches between onboarding, home, countdown, SOS and safe
/// based on [SosController.phase].
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.controller});
  final SosController controller;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  @override
  void initState() {
    super.initState();
    if (widget.controller.settings.onboarded) {
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.controller.start());
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final Widget page;
        if (!c.settings.onboarded) {
          page = SettingsScreen(key: const ValueKey('setup'), controller: c, firstRun: true);
        } else {
          page = switch (c.phase) {
            Phase.idle => HomeScreen(key: const ValueKey('home'), controller: c),
            Phase.countdown => CountdownScreen(key: const ValueKey('countdown'), controller: c),
            Phase.sos => SosScreen(key: const ValueKey('sos'), controller: c),
            Phase.safe => SafeScreen(key: const ValueKey('safe'), controller: c),
          };
        }
        return PopScope(
          // Back must never dismiss an active alert. On the home screen, Back
          // would also *finish* the Android activity, and MainActivity.onDestroy
          // stops background protection - so power x5, the tile and motion
          // detection silently die. Send the app to the background instead.
          canPop: !c.settings.onboarded,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && c.phase == Phase.idle) NativeBridge.moveToBackground();
          },
          child: AnimatedSwitcher(duration: const Duration(milliseconds: 400), child: page),
        );
      },
    );
  }
}
