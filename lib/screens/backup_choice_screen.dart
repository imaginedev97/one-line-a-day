import 'package:flutter/material.dart';

import '../main.dart';
import '../services/auth.dart';
import '../services/drive_backup.dart';
import '../services/settings.dart';
import '../services/vault_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'phrase_screen.dart';
import 'secure_setup_screen.dart';

/// Step 1 of setup, and also "Change where backups go" from Your data.
class BackupChoiceScreen extends StatefulWidget {
  final bool fromSettings;
  const BackupChoiceScreen({super.key, this.fromSettings = false});

  @override
  State<BackupChoiceScreen> createState() => _BackupChoiceScreenState();
}

class _Option {
  final String name;
  final String note;
  final BackupProvider? provider; // null = coming later
  final IconData icon;
  final bool warn;
  const _Option(this.name, this.note, this.provider, this.icon, {this.warn = false});
}

const _options = [
  _Option('Google Drive', 'Recommended · works on Android and iPhone', BackupProvider.googleDrive,
      Icons.cloud_outlined),
  _Option('iCloud', 'Coming soon', null, Icons.cloud_outlined),
  _Option('Dropbox', 'Coming soon', null, Icons.cloud_outlined),
  _Option('OneDrive', 'Coming soon', null, Icons.cloud_outlined),
  _Option('This phone only', 'No backup. Lose the phone, lose the vault', BackupProvider.phoneOnly,
      Icons.smartphone, warn: true),
];

class _BackupChoiceScreenState extends State<BackupChoiceScreen> {
  final s = Settings.instance;
  late BackupProvider _pick = s.backup;
  late bool _wifi = s.wifiOnly;
  late bool _video = s.includeVideo;
  bool _busy = false;

  Future<void> _continue() async {
    setState(() => _busy = true);
    try {
      if (_pick == BackupProvider.googleDrive) {
        final ok = await AppLockGuard.run(DriveBackup.instance.connect);
        if (!ok) {
          if (mounted) toast(context, "Couldn't connect to Google Drive. Try again.");
          return;
        }
      }
      s.backup = _pick;
      s.wifiOnly = _wifi;
      s.includeVideo = _video;
      s.backupEnabled = _pick == BackupProvider.googleDrive;
      if (!mounted) return;
      if (widget.fromSettings) {
        if (_pick == BackupProvider.googleDrive) {
          VaultService.instance.backupEverything();
        }
        Navigator.of(context).pop();
      } else {
        push(context, const SecureSetupScreen());
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    final ok = await AppLockGuard.run(DriveBackup.instance.connect);
    if (!mounted) return;
    if (!ok) {
      toast(context, "Couldn't connect to Google Drive.");
      return;
    }
    s.backup = BackupProvider.googleDrive;
    push(context, const PhraseScreen(restoreFromDrive: true));
  }

  @override
  Widget build(BuildContext context) {
    return AppPage(
      gap: 18,
      children: [
        if (widget.fromSettings)
          const TopBar('Backup')
        else
          const Text('STEP 1 OF 2', style: label),
        Text('Where should your backup live?', style: heading(28)),
        const Text(
            'Everything is encrypted on your phone first. Your cloud only ever sees locked files.',
            style: body),
        Column(children: [
          for (final o in _options) ...[
            _OptionTile(
              option: o,
              selected: o.provider != null && o.provider == _pick,
              onTap: o.provider == null ? null : () => setState(() => _pick = o.provider!),
            ),
            const SizedBox(height: 8),
          ],
        ]),
        if (_pick == BackupProvider.googleDrive)
          Column(children: [
            _Switch('Back up on Wi-Fi only', _wifi, (v) => setState(() => _wifi = v)),
            _Switch('Include video (about 3 GB a year)', _video,
                (v) => setState(() => _video = v)),
          ]),
      ],
      bottom: [
        PrimaryButton(
          _pick == BackupProvider.googleDrive
              ? (widget.fromSettings ? 'Save and connect Google Drive' : 'Connect Google Drive')
              : (widget.fromSettings ? 'Save' : 'Continue without backup'),
          busy: _busy,
          onPressed: _continue,
        ),
        if (!widget.fromSettings)
          TextButton(
            onPressed: _restore,
            child: const Text('New phone? Restore my vault from Google Drive'),
          ),
      ],
    );
  }
}

class _OptionTile extends StatelessWidget {
  final _Option option;
  final bool selected;
  final VoidCallback? onTap;
  const _OptionTile({required this.option, required this.selected, this.onTap});

  @override
  Widget build(BuildContext context) {
    final disabled = onTap == null;
    return Semantics(
      selected: selected,
      button: true,
      enabled: !disabled,
      child: Opacity(
        opacity: disabled ? 0.5 : 1,
        child: CardBox(
          onTap: onTap,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          color: selected ? const Color(0xFF211F1A) : C.card,
          border: selected ? C.accent : C.line,
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: option.warn ? const Color(0xFF3A2A2A) : const Color(0xFF2B3A55),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(option.icon, size: 20, color: C.text),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(option.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
                const SizedBox(height: 2),
                Text(option.note,
                    style: TextStyle(fontSize: 12, color: option.warn ? C.danger : C.muted)),
              ]),
            ),
            Icon(selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                color: selected ? C.accent : C.faint),
          ]),
        ),
      ),
    );
  }
}

class _Switch extends StatelessWidget {
  final String text;
  final bool value;
  final ValueChanged<bool> onChanged;
  const _Switch(this.text, this.value, this.onChanged);

  @override
  Widget build(BuildContext context) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(text, style: const TextStyle(fontSize: 15)),
        value: value,
        activeColor: C.onAccent,
        activeTrackColor: C.accent,
        onChanged: onChanged,
      );
}
