import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../services/settings.dart';
import '../theme.dart';
import 'backup_choice_screen.dart';
import 'lock_screen.dart';
import 'onboarding_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _c.forward();
    _timer = Timer(const Duration(milliseconds: 1800), _next);
  }

  void _next() {
    if (!mounted) return;
    final s = Settings.instance;
    goTo(
        context,
        s.setupDone
            ? const LockScreen()
            : s.onboardingSeen
                ? const BackupChoiceScreen()
                : const OnboardingScreen());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).disableAnimations;
    final fade = reduce ? const AlwaysStoppedAnimation(1.0) : CurvedAnimation(parent: _c, curve: Curves.easeOut);
    final line = reduce
        ? const AlwaysStoppedAnimation(1.0)
        : CurvedAnimation(parent: _c, curve: const Interval(0.3, 1, curve: Curves.easeOut));

    return Scaffold(
      body: GestureDetector(
        onTap: _next,
        child: Container(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.15),
              radius: 0.8,
              colors: [Color(0xFF2A2417), C.bg],
            ),
          ),
          child: SafeArea(
            child: Column(children: [
              Expanded(
                child: FadeTransition(
                  opacity: fade,
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Container(
                      width: 112,
                      height: 112,
                      decoration: BoxDecoration(
                        color: C.card,
                        borderRadius: BorderRadius.circular(32),
                        border: Border.all(color: C.line2, width: 1.5),
                      ),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        const Icon(Icons.nightlight_outlined, size: 40, color: C.accent),
                        const SizedBox(height: 14),
                        AnimatedBuilder(
                          animation: line,
                          builder: (_, __) => Container(
                            width: 72 * line.value,
                            height: 3,
                            decoration: BoxDecoration(
                                color: C.accent, borderRadius: BorderRadius.circular(2)),
                          ),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 28),
                    Text('One Line a Day', style: heading(34)),
                    const SizedBox(height: 12),
                    Text('Personal media. Not social media.',
                        textAlign: TextAlign.center,
                        style: heading(19, weight: FontWeight.w600, color: C.accent)),
                    const SizedBox(height: 10),
                    const Text('One line today. A memory next year.',
                        textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: C.soft, height: 1.5)),
                  ]),
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(bottom: 32),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.lock_outline, size: 14, color: C.muted),
                  SizedBox(width: 6),
                  Text('Private by design', style: small),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
