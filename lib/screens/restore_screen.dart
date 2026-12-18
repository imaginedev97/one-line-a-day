import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../services/auth.dart';
import '../services/biometric_guard.dart';
import '../services/drive_backup.dart';
import '../services/reminders.dart';
import '../services/settings.dart';
import '../services/trusted_clock.dart';
import '../services/vault_service.dart';
import '../services/widget_sync.dart';
import '../theme.dart';
import '../widgets.dart';
import 'backup_choice_screen.dart';
import 'today_screen.dart';

/// New phone, or the app was reinstalled: sign in to the same Google
/// account and everything comes back. No words to remember.
class RestoreScreen extends StatefulWidget {
  const RestoreScreen({super.key});

  @override
  State<RestoreScreen> createState() => _RestoreScreenState();
}

class _RestoreScreenState extends State<RestoreScreen> {
  bool _busy = false;
  String? _status;
  bool _failed = false;

  Future<void> _restore() async {
    setState(() {
      _busy = true;
      _failed = false;
      _status = 'Signing in to Google…';
    });
    try {
      if (await DriveBackup.instance.linkedEmail() == null &&
          !await AppLockGuard.run(DriveBackup.instance.connect)) {
        setState(() {
          _failed = true;
          _status = "Couldn't sign in to Google. Try again.";
        });
        return;
      }
      setState(() => _status = 'Downloading your vault…');
      final vault = VaultService.instance;
      await vault.restoreFromDrive();
      final s = Settings.instance
        ..backup = BackupProvider.googleDrive
        ..backupEnabled = true
        ..setupDone = true
        ..onboardingSeen = true
        ..keyBackedUp = true;
      s.pendingUploads = {};
      if (!await Auth.check('Confirm your fingerprint to open your vault')) {
        setState(() {
          _failed = true;
          _status = 'Restored. Confirm your fingerprint to open it.';
        });
        return;
      }
      await BiometricGuard.enroll();
      TrustedClock.instance.sync();
      Reminders.instance.refresh(vault.entries);
      WidgetSync.update();
      if (mounted) goTo(context, const TodayScreen());
    } catch (e) {
      setState(() {
        _failed = true;
        _status = e is StateError ? e.message : 'Something went wrong: $e';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = DriveBackup.instance.accountEmail;
    return AppPage(
      gap: 18,
      children: [
        const TopBar(''),
        Text('Restore your vault', style: heading(28)),
        const Text(
            'Sign in to the Google account you used for backup. Your memories and their key '
            'come back to this phone. No words to remember.',
            style: body),
        if (email != null) Pill('Google account: $email'),
        if (_status != null)
          CardBox(
            color: _failed ? const Color(0xFF2A1C1C) : C.card,
            border: _failed ? const Color(0xFF5A2A2A) : C.line,
            child: Row(children: [
              if (_busy)
                const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              else
                Icon(_failed ? Icons.error_outline : Icons.check_circle_outline,
                    color: _failed ? C.danger : C.ok),
              const SizedBox(width: 14),
              Expanded(child: Text(_status!, style: const TextStyle(color: C.soft, height: 1.4))),
            ]),
          ),
      ],
      bottom: [
        PrimaryButton(_failed ? 'Try again' : 'Restore from Google Drive',
            icon: Icons.cloud_download_outlined, busy: _busy, onPressed: _restore),
        TextButton(
          onPressed: _busy ? null : () => goTo(context, const BackupChoiceScreen()),
          child: const Text('Start a new vault instead', style: TextStyle(color: C.soft)),
        ),
      ],
    );
  }
}
