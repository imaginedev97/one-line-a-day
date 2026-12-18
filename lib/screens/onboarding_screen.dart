import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../services/settings.dart';
import '../theme.dart';
import '../widgets.dart';
import 'backup_choice_screen.dart';

/// Three short screens before setup.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _Slide {
  final IconData icon;
  final String title;
  final String text;
  const _Slide(this.icon, this.title, this.text);
}

const _slides = [
  _Slide(Icons.nightlight_outlined, 'Personal media.\nNot social media.',
      'No feed. No likes. No audience. Just one line a day, for you.'),
  _Slide(Icons.lock_clock, 'Sealed for a year',
      'Write one line about today and tap Seal. It stays locked until the same date next year.'),
  _Slide(Icons.fingerprint, 'Only you can open it',
      'Your fingerprint opens the app, everything is encrypted on your phone, and nobody else '
          'ever reads it.'),
];

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pages = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _done() {
    Settings.instance.onboardingSeen = true;
    goTo(context, const BackupChoiceScreen());
  }

  void _next() {
    if (_page == _slides.length - 1) return _done();
    final reduce = MediaQuery.of(context).disableAnimations;
    _pages.nextPage(
        duration: Duration(milliseconds: reduce ? 1 : 350), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final last = _page == _slides.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
                onPressed: _done, child: const Text('Skip', style: TextStyle(color: C.soft))),
          ),
          Expanded(
            child: PageView(
              controller: _pages,
              onPageChanged: (i) => setState(() => _page = i),
              children: [
                for (final s in _slides)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Container(
                        width: 104,
                        height: 104,
                        decoration: BoxDecoration(
                          color: C.card,
                          shape: BoxShape.circle,
                          border: Border.all(color: C.line2, width: 1.5),
                        ),
                        child: Icon(s.icon, size: 46, color: C.accent),
                      ),
                      const SizedBox(height: 32),
                      Text(s.title, textAlign: TextAlign.center, style: heading(30)),
                      const SizedBox(height: 14),
                      Text(s.text, textAlign: TextAlign.center, style: body),
                    ]),
                  ),
              ],
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < _slides.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: i == _page ? 22 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: i == _page ? C.accent : C.line2,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
            child: PrimaryButton(last ? 'Get started' : 'Next', onPressed: _next),
          ),
        ]),
      ),
    );
  }
}
