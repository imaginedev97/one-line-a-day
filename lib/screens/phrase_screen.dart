import 'package:flutter/material.dart';

import '../main.dart';
import '../services/biometric_guard.dart';
import '../services/crypto_service.dart';
import '../services/reminders.dart';
import '../services/settings.dart';
import '../services/trusted_clock.dart';
import '../services/vault_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'today_screen.dart';

/// Unlock with the 12-word recovery phrase.
/// With [restoreFromDrive], first downloads the vault (new phone).
class PhraseScreen extends StatefulWidget {
  final bool restoreFromDrive;
  final bool fingerprintsChanged;
  const PhraseScreen({super.key, this.restoreFromDrive = false, this.fingerprintsChanged = false});

  @override
  State<PhraseScreen> createState() => _PhraseScreenState();
}

class _PhraseScreenState extends State<PhraseScreen> {
  final _ctrl = TextEditingController();
  bool _busy = false;
  String? _status;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final words = CryptoService.normalise(_ctrl.text.split(RegExp(r'[\s,]+')));
    if (words.length != 12) {
      setState(() => _status = 'Enter all 12 words (you have ${words.length}).');
      return;
    }
    setState(() {
      _busy = true;
      _status = null;
    });
    final vault = VaultService.instance;
    try {
      if (widget.restoreFromDrive) {
        setState(() => _status = 'Downloading your vault…');
        await vault.restoreFromDrive();
      }
      final wrapped = await vault.readWrappedKey();
      if (wrapped == null) {
        setState(() => _status = widget.restoreFromDrive
            ? 'No vault found in this Google Drive account.'
            : 'No vault key on this phone. Restore from Google Drive instead.');
        return;
      }
      setState(() => _status = 'Checking your phrase…');
      final ok = await CryptoService.instance.unlockWithPhrase(words, wrapped);
      if (!ok) {
        setState(() => _status = "That phrase doesn't match. Check the words and their order.");
        return;
      }
      await vault.load();
      await BiometricGuard.enroll(); // trust the phone's current fingerprints from now on
      Settings.instance.setupDone = true;
      TrustedClock.instance.sync();
      Reminders.instance.refresh(vault.entries);
      if (mounted) goTo(context, const TodayScreen());
    } catch (e) {
      setState(() => _status = 'Something went wrong: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppPage(
      gap: 18,
      children: [
        const TopBar(''),
        Text(widget.restoreFromDrive ? 'Restore your vault' : 'Enter your recovery phrase',
            style: heading(28)),
        if (widget.fingerprintsChanged)
          const CardBox(
            color: C.warmCard,
            border: C.warmLine,
            child: Text(
                'A fingerprint was added or changed on this phone, so your vault locked itself. '
                'Enter your recovery phrase to open it again.',
                style: TextStyle(color: C.soft, height: 1.45)),
          ),
        const Text('Type the 12 words you wrote down, in order, separated by spaces.',
            style: body),
        TextField(
          controller: _ctrl,
          minLines: 4,
          maxLines: 6,
          autocorrect: false,
          enableSuggestions: false,
          keyboardType: TextInputType.visiblePassword,
          style: const TextStyle(fontSize: 18, height: 1.5),
          decoration: InputDecoration(
            hintText: 'word word word …',
            filled: true,
            fillColor: C.card,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: const BorderSide(color: C.line)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: const BorderSide(color: C.line)),
          ),
        ),
        if (_status != null) Text(_status!, style: const TextStyle(color: C.soft)),
      ],
      bottom: [
        PrimaryButton(widget.restoreFromDrive ? 'Restore' : 'Unlock', busy: _busy, onPressed: _go),
      ],
    );
  }
}
