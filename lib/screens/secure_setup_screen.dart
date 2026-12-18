import 'package:material_ui/material_ui.dart';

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

/// Step 2 of setup: confirm the fingerprint, make the vault key, and (with
/// Google Drive) back the key up so a new phone can restore by signing in.
class SecureSetupScreen extends StatefulWidget {
  const SecureSetupScreen({super.key});

  @override
  State<SecureSetupScreen> createState() => _SecureSetupScreenState();
}

class _SecureSetupScreenState extends State<SecureSetupScreen> {
  bool? _biometrics;
  bool _busy = false;

  bool get _drive => Settings.instance.backup == BackupProvider.googleDrive;

  @override
  void initState() {
    super.initState();
    Auth.biometricsReady().then((bio) {
      if (mounted) setState(() => _biometrics = bio);
    });
  }

  Future<void> _finish() async {
    setState(() => _busy = true);
    try {
      final ok = await Auth.check('Confirm your fingerprint to finish');
      if (!mounted) return;
      if (!ok) {
        toast(context, 'Fingerprint not recognised. Try again.');
        return;
      }
      final vault = VaultService.instance;
      await CryptoService.instance.createVault();
      if (_drive && !await vault.backupKey()) {
        if (mounted) {
          toast(context, "Couldn't reach Google Drive. Your backup will finish next time you're online.");
        }
      }
      await BiometricGuard.enroll();
      Settings.instance.setupDone = true;
      await vault.load();
      TrustedClock.instance.sync();
      if (await Reminders.instance.requestPermission()) {
        await Reminders.instance.refresh(vault.entries);
      }
      if (mounted) goTo(context, const TodayScreen());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _row(IconData icon, Color colour, String title, String text) => CardBox(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          CircleAvatar(radius: 22, backgroundColor: C.cardHi, child: Icon(icon, color: colour, size: 24)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
              const SizedBox(height: 3),
              Text(text, style: const TextStyle(fontSize: 13, color: C.muted, height: 1.4)),
            ]),
          ),
        ]),
      );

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
    return AppPage(
      gap: 16,
      children: [
        const Text('STEP 2 OF 2', style: label),
        Text('Lock your vault', style: heading(28)),
        const Text('Your fingerprint opens it every day. Nobody else can.', style: body),
        _row(Icons.fingerprint, C.accent, 'Fingerprint unlock',
            'Uses the fingerprints on this phone, not your phone PIN'),
        if (_drive)
          _row(Icons.cloud_done_outlined, C.ok, 'Safe if you change phones',
              'Sign in to the same Google account on a new phone and everything comes back.')
        else
          CardBox(
            color: const Color(0xFF2A1C1C),
            border: const Color(0xFF5A2A2A),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: const Row(children: [
              Icon(Icons.warning_amber_rounded, color: C.danger),
              SizedBox(width: 14),
              Expanded(
                child: Text(
                    'No backup: if this phone is lost or reset, your memories are gone. '
                    'You can link Google Drive later in Settings.',
                    style: TextStyle(fontSize: 13, color: C.soft, height: 1.45)),
              ),
            ]),
          ),
        _row(Icons.pin_outlined, C.muted, 'New fingerprint? PIN first',
            "If a fingerprint is added to this phone, you'll confirm with your phone's PIN "
                'before the vault opens again.'),
      ],
      bottom: [
        PrimaryButton('Open my vault',
            icon: Icons.fingerprint, busy: _busy || _biometrics == null, onPressed: _finish),
      ],
    );
  }
}
