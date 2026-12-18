import 'package:material_ui/material_ui.dart';

import 'screens/lock_screen.dart';
import 'screens/splash_screen.dart';
import 'services/auth.dart';
import 'services/crypto_service.dart';
import 'services/reminders.dart';
import 'services/settings.dart';
import 'services/vault_service.dart';
import 'theme.dart';

final navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Settings.instance.load();
  await VaultService.instance.init();
  await Reminders.instance.init();
  runApp(const OneLineADayApp());
}

class OneLineADayApp extends StatefulWidget {
  const OneLineADayApp({super.key});

  @override
  State<OneLineADayApp> createState() => _OneLineADayAppState();
}

/// Locks the vault whenever the app goes to the background.
class _OneLineADayAppState extends State<OneLineADayApp> with WidgetsBindingObserver {
  bool _lockedWhileAway = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final crypto = CryptoService.instance;
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      if (!AppLockGuard.isSuspended && crypto.isUnlocked && Settings.instance.setupDone) {
        crypto.lock();
        _lockedWhileAway = true;
      }
    } else if (state == AppLifecycleState.resumed && _lockedWhileAway) {
      _lockedWhileAway = false;
      navigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LockScreen()),
        (_) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'One Line a Day',
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const SplashScreen(),
    );
  }
}

/// Replaces the whole navigation stack.
void goTo(BuildContext context, Widget screen) {
  Navigator.of(context).pushAndRemoveUntil(
    PageRouteBuilder(
      pageBuilder: (_, __, ___) => screen,
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
      transitionDuration: const Duration(milliseconds: 350),
    ),
    (_) => false,
  );
}

Future<T?> push<T>(BuildContext context, Widget screen) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => screen));
