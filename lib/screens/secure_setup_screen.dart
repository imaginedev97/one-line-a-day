import 'dart:math';

import 'package:flutter/material.dart';

import '../main.dart';
import '../services/auth.dart';
import '../services/biometric_guard.dart';
import '../services/crypto_service.dart';
import '../services/reminders.dart';
import '../services/settings.dart';
import '../services/trusted_clock.dart';
import '../services/vault_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'today_screen.dart';

/// Step 2 of setup: fingerprint + recovery phrase.
class SecureSetupScreen extends StatefulWidget {
  const SecureSetupScreen({super.key});

  /// Automated tests only: the words last shown, so the test can answer the check.
  static List<String>? debugLastWords;

  @override
  State<SecureSetupScreen> createState() => _SecureSetupScreenState();
}

class _SecureSetupScreenState extends State<SecureSetupScreen> {
  List<String>? _words;
  bool? _biometrics;
  bool _show = false;
  bool _saved = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    final bio = await Auth.biometricsReady();
    if (!mounted) return;
    setState(() => _biometrics = bio);
    if (!bio) return;
    final vault = await CryptoService.instance.createVault();
    await VaultService.instance.saveWrappedKey(vault.wrappedKey);
    SecureSetupScreen.debugLastWords = vault.words;
    if (mounted) setState(() => _words = vault.words);
  }

  /// Asks for two of the words back, so people really write them down.
  Future<bool> _checkPhrase() async {
    final words = _words!;
    final rnd = Random();
    final a = rnd.nextInt(6); // one from the first half
    final b = 6 + rnd.nextInt(6); // one from the second half
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _PhraseCheckDialog(words: words, a: a, b: b),
    );
    return ok == true;
  }

  Future<void> _finish() async {
    if (!await _checkPhrase()) {
      if (mounted) toast(context, "Those words don't match. Check what you wrote down.");
      return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    final ok = await Auth.check('Confirm your fingerprint to finish');
    if (!mounted) return;
    if (!ok) {
      setState(() => _busy = false);
      toast(context, 'Fingerprint not recognised. Try again.');
      return;
    }
    await BiometricGuard.enroll();
    Settings.instance.setupDone = true;
    await VaultService.instance.load();
    TrustedClock.instance.sync();
    if (await Reminders.instance.requestPermission()) {
      await Reminders.instance.refresh(VaultService.instance.entries);
    }
    if (mounted) goTo(context, const TodayScreen());
  }

  @override
  Widget build(BuildContext context) {
    if (_biometrics == false) {
      return const AppPage(children: [
        Text('STEP 2 OF 2', style: label),
        Text('Add a fingerprint first',
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
        Text(
            "This phone doesn't have a fingerprint set up. Add one in your phone's settings "
            '(Security › Fingerprint), then come back.',
            style: body),
      ]);
    }
    final words = _words;
    return AppPage(
      gap: 18,
      children: [
        const Text('STEP 2 OF 2', style: label),
        Text('Lock your vault', style: heading(28)),
        const Text(
            'Your fingerprint opens it every day. The recovery phrase is your spare key.',
            style: body),
        CardBox(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(children: const [
            CircleAvatar(
                radius: 22,
                backgroundColor: C.cardHi,
                child: Icon(Icons.fingerprint, color: C.accent, size: 26)),
            SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Fingerprint unlock', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
                SizedBox(height: 2),
                Text('Uses the fingerprints on this phone', style: TextStyle(fontSize: 12, color: C.muted)),
              ]),
            ),
            Icon(Icons.check, color: C.ok, size: 18),
            SizedBox(width: 4),
            Text('On', style: TextStyle(color: C.ok, fontWeight: FontWeight.w600)),
          ]),
        ),
        CardBox(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Expanded(
                  child: Text('Your recovery phrase',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500))),
              OutlinedButton(
                onPressed: words == null ? null : () => setState(() => _show = !_show),
                style: OutlinedButton.styleFrom(
                    foregroundColor: C.text,
                    side: const BorderSide(color: C.line2),
                    shape: const StadiumBorder()),
                child: Text(_show ? 'Hide' : 'Show'),
              ),
            ]),
            const SizedBox(height: 12),
            if (words == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(
                    child: Column(children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('Making your keys…', style: small),
                ])),
              )
            else
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 2.9,
                children: [
                  for (var i = 0; i < words.length; i++)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        color: C.bg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: C.line),
                      ),
                      child: Row(children: [
                        SizedBox(
                            width: 18,
                            child: Text('${i + 1}',
                                style: const TextStyle(fontSize: 11, color: C.muted))),
                        Expanded(
                          child: Text(_show ? words[i] : '••••••',
                              overflow: TextOverflow.fade,
                              softWrap: false,
                              style: TextStyle(
                                  fontSize: 13, color: _show ? C.text : C.faint)),
                        ),
                      ]),
                    ),
                ],
              ),
            const SizedBox(height: 12),
            const Text(
                "Write it on paper. Don't screenshot it. We never see it and can't recover it for you.",
                style: TextStyle(fontSize: 12, color: C.muted, height: 1.5)),
          ]),
        ),
        const CardBox(
          color: C.warmCard,
          border: C.warmLine,
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.info_outline, size: 18, color: C.accent),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                  'If a new fingerprint is added to this phone, the vault locks until you enter this phrase.',
                  style: TextStyle(fontSize: 13, color: C.soft, height: 1.45)),
            ),
          ]),
        ),
      ],
      bottom: [
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _saved,
          activeColor: C.accent,
          checkColor: C.onAccent,
          onChanged: words == null ? null : (v) => setState(() => _saved = v ?? false),
          title: const Text("I've written down my recovery phrase", style: TextStyle(fontSize: 15)),
        ),
        PrimaryButton('Open my vault', busy: _busy, onPressed: _saved ? _finish : null),
      ],
    );
  }
}


/// Owns its own text boxes, so they live exactly as long as the pop-up.
class _PhraseCheckDialog extends StatefulWidget {
  final List<String> words;
  final int a, b;
  const _PhraseCheckDialog({required this.words, required this.a, required this.b});

  @override
  State<_PhraseCheckDialog> createState() => _PhraseCheckDialogState();
}

class _PhraseCheckDialogState extends State<_PhraseCheckDialog> {
  final _ca = TextEditingController();
  final _cb = TextEditingController();

  @override
  void dispose() {
    _ca.dispose();
    _cb.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: C.card,
      title: const Text('Quick check'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Type these two words from your paper, to make sure you have them.',
              style: body),
          const SizedBox(height: 12),
          TextField(
              key: const Key('check-a'),
              controller: _ca,
              autocorrect: false,
              decoration: InputDecoration(labelText: 'Word ${widget.a + 1}')),
          const SizedBox(height: 8),
          TextField(
              key: const Key('check-b'),
              controller: _cb,
              autocorrect: false,
              decoration: InputDecoration(labelText: 'Word ${widget.b + 1}')),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Back')),
        FilledButton(
          onPressed: () => Navigator.pop(
              context,
              _ca.text.trim().toLowerCase() == widget.words[widget.a] &&
                  _cb.text.trim().toLowerCase() == widget.words[widget.b]),
          child: const Text('Check'),
        ),
      ],
    );
  }
}
