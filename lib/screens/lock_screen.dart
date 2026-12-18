import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../services/auth.dart';
import '../services/biometric_guard.dart';
import '../services/crypto_service.dart';
import '../services/reminders.dart';
import '../services/widget_sync.dart';
import '../services/trusted_clock.dart';
import '../services/vault_service.dart';
import '../theme.dart';
import 'restore_screen.dart';
import 'today_screen.dart';

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  Future<void> _unlock() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!await CryptoService.instance.hasStoredKey()) {
        // e.g. app data was cleared: the Google Drive backup can bring it back
        if (mounted) goTo(context, const RestoreScreen());
        return;
      }
      if (await BiometricGuard.changed()) {
        // Someone added a fingerprint: the phone's PIN (not a fingerprint) must confirm.
        final pinOk = await Auth.confirmPhonePin(
            'A fingerprint was added to this phone. Enter your phone PIN to open your vault.');
        if (!pinOk) {
          if (mounted) {
            setState(() => _error =
                'A new fingerprint was added. Confirm with your phone PIN to open the vault.');
          }
          return;
        }
        await BiometricGuard.enroll(); // trust the phone's fingerprints from now on
      } else {
        final ok = await Auth.check('Open your vault');
        if (!ok) {
          if (mounted) setState(() => _error = 'Not recognised. Touch the sensor to try again.');
          return;
        }
      }
      await CryptoService.instance.loadKeyFromDevice();
      BiometricGuard.ensureEnrolled();
      await VaultService.instance.load();
      TrustedClock.instance.sync();
      VaultService.instance.syncBackup();
      VaultService.instance.backupKey(); // in case it couldn't upload before
      Reminders.instance.refresh(VaultService.instance.entries);
      WidgetSync.update();
      if (mounted) goTo(context, const TodayScreen());
    } catch (e) {
      if (mounted) setState(() => _error = "Couldn't open the vault. Please try again.");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 64, 32, 32),
          child: Column(children: [
            const Icon(Icons.nightlight_outlined, color: C.accent, size: 40),
            const SizedBox(height: 12),
            Text('One Line a Day', style: heading(30)),
            const SizedBox(height: 10),
            const Text('Your memories are sealed.\nOnly you can open them.',
                textAlign: TextAlign.center, style: body),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Semantics(
                  button: true,
                  label: 'Unlock with fingerprint',
                  child: GestureDetector(
                    onTap: _unlock,
                    child: Container(
                      width: 132,
                      height: 132,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: C.card,
                        border: Border.all(color: C.line2, width: 1.5),
                        boxShadow: const [BoxShadow(color: Color(0xFF171A24), spreadRadius: 14)],
                      ),
                      child: _busy
                          ? const Padding(
                              padding: EdgeInsets.all(48), child: CircularProgressIndicator())
                          : const Icon(Icons.fingerprint, size: 72, color: C.accent),
                    ),
                  ),
                ),
                const SizedBox(height: 36),
                Text(_error ?? 'Touch the sensor to open your vault',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: _error == null ? C.text : C.danger)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
