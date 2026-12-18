import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../config.dart';
import '../main.dart';
import '../services/ads.dart';
import '../services/auth.dart';
import '../services/drive_backup.dart';
import '../services/reminders.dart';
import '../services/screen_guard.dart';
import '../services/settings.dart';
import '../services/vault_service.dart';
import '../services/year_book.dart';
import '../theme.dart';
import '../widgets.dart';
import 'backup_choice_screen.dart';
import 'splash_screen.dart';

/// Backup drives, reminders, your data, testing tools and deleting.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _vault = VaultService.instance;
  final _s = Settings.instance;
  Map<String, int>? _sizes;
  String? _email;
  bool _checkingAccount = true;
  bool _exporting = false;
  bool _syncing = false;
  bool _linking = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final sizes = await _vault.storageBytes();
    final email = _s.backup == BackupProvider.googleDrive
        ? await DriveBackup.instance.linkedEmail()
        : null;
    if (mounted) {
      setState(() {
        _sizes = sizes;
        _email = email;
        _checkingAccount = false;
      });
    }
  }

  String _mb(int bytes) => bytes >= 1 << 30
      ? '${(bytes / (1 << 30)).toStringAsFixed(1)} GB'
      : '${(bytes / (1 << 20)).toStringAsFixed(1)} MB';

  // ---------- backup drives ----------

  Future<void> _link() async {
    setState(() => _linking = true);
    try {
      final ok = await AppLockGuard.run(DriveBackup.instance.connect);
      if (!ok) {
        if (mounted) toast(context, "Couldn't link Google Drive. Try again.");
        return;
      }
      _s.backup = BackupProvider.googleDrive;
      _s.backupEnabled = true;
      await _refresh();
      if (mounted) toast(context, 'Google Drive linked. Backing up…');
      await _vault.backupEverything();
      if (mounted) setState(() {});
    } finally {
      if (mounted) setState(() => _linking = false);
    }
  }

  Future<void> _unlink() async {
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: C.card,
        title: const Text('Unlink Google Drive?'),
        content: const Text(
            'New memories will stay on this phone only. Your existing backup stays in your '
            'Google Drive until you delete it, so you can link again later.',
            style: body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Unlink')),
        ],
      ),
    );
    if (go != true) return;
    await DriveBackup.instance.disconnect();
    _s.backup = BackupProvider.phoneOnly;
    _s.backupEnabled = false;
    _s.keyBackedUp = false;
    await _refresh();
  }

  Future<void> _backupNow() async {
    setState(() => _syncing = true);
    try {
      await _vault.backupEverything();
      if (mounted) {
        toast(context,
            _s.pendingUploads.isEmpty ? 'Backed up.' : "Some files couldn't upload. Will retry.");
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  // ---------- reminders ----------

  Future<void> _setReminder(void Function() change, {bool turningOn = false}) async {
    if (turningOn && !await Reminders.instance.requestPermission()) {
      if (mounted) toast(context, "Notifications are off for this app in your phone's settings.");
      return;
    }
    setState(change);
    await Reminders.instance.refresh(_vault.entries);
  }

  Future<void> _pickTime(TimeOfDay initial, Future<void> Function(int h, int m) save) async {
    final t = await showTimePicker(context: context, initialTime: initial);
    if (t == null) return;
    await save(t.hour, t.minute);
    await Reminders.instance.refresh(_vault.entries);
    if (mounted) setState(() {});
  }

  // ---------- data ----------

  Future<void> _export() async {
    if (!await Auth.check('Confirm to export your memories')) return;
    setState(() => _exporting = true);
    try {
      final zip = await _vault.exportZip();
      await AppLockGuard.run(() => SharePlus.instance.share(ShareParams(
          files: [XFile(zip.path)], subject: 'One Line a Day export', text: 'My One Line a Day memories')));
      zip.delete().ignore();
    } catch (e) {
      if (mounted) toast(context, 'Export failed: $e');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  bool _makingBook = false;

  Future<void> _yearBook() async {
    if (YearBook.openEntries().isEmpty) {
      toast(context, 'Nothing has opened yet. Your book fills up as memories unseal.');
      return;
    }
    if (!await Auth.check('Confirm to make your Year in review')) return;
    setState(() => _makingBook = true);
    try {
      final pdf = await YearBook.build();
      await AppLockGuard.run(() => SharePlus.instance
          .share(ShareParams(files: [XFile(pdf.path)], subject: 'One Line a Day: Year in review')));
      pdf.delete().ignore();
    } catch (e) {
      if (mounted) toast(context, "Couldn't make the book: $e");
    } finally {
      if (mounted) setState(() => _makingBook = false);
    }
  }

  Future<void> _adChoices() async {
    final shown = await AppLockGuard.run(Ads.showPrivacyOptions);
    if (!shown && mounted) {
      toast(context, 'No ad choices needed where you are. Ads are never personalised.');
    }
  }

  Future<void> _addTestData() async {
    final n = await _vault.addTestEntries();
    await _refresh();
    if (mounted) toast(context, 'Added $n test memories. Two of them unlock today.');
  }

  Future<void> _removeTestData() async {
    final n = await _vault.removeTestEntries();
    await _refresh();
    if (mounted) toast(context, 'Removed $n test memories. Your real ones are untouched.');
  }

  Future<void> _delete() async {
    final ctrl = TextEditingController();
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          backgroundColor: C.card,
          title: const Text('Delete your vault for good?'),
          content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'This permanently deletes every memory on this phone'
                  '${_s.backup == BackupProvider.googleDrive ? ' and in your Google Drive backup' : ''}. '
                  'It cannot be undone. Export first if you want a copy.',
                  style: body,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  onChanged: (_) => setD(() {}),
                  decoration: const InputDecoration(labelText: 'Type DELETE to confirm'),
                ),
              ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            TextButton(
              onPressed: ctrl.text.trim() == 'DELETE' ? () => Navigator.pop(c, true) : null,
              child: const Text('Delete everything', style: TextStyle(color: C.danger)),
            ),
          ],
        ),
      ),
    );
    // Dispose only after the dialog's closing animation has finished.
    Future<void>.delayed(const Duration(seconds: 1), ctrl.dispose);
    if (go != true) return;
    if (!await Auth.check('Confirm to delete your vault')) return;
    await _vault.deleteEverything();
    if (mounted) goTo(context, const SplashScreen());
  }

  // ---------- UI ----------

  Widget _switch(String title, String? subtitle, bool value, ValueChanged<bool> onChanged) =>
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: subtitle == null ? null : Text(subtitle, style: small),
        value: value,
        activeThumbColor: C.onAccent,
        activeTrackColor: C.accent,
        onChanged: onChanged,
      );

  Widget _timeRow(String title, int h, int m, Future<void> Function(int, int) save) => ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        trailing: Text(TimeOfDay(hour: h, minute: m).format(context),
            style: const TextStyle(color: C.accent, fontSize: 15, fontWeight: FontWeight.w600)),
        onTap: () => _pickTime(TimeOfDay(hour: h, minute: m), save),
      );

  Widget _driveCard() {
    final linked = _s.backup == BackupProvider.googleDrive && _email != null;
    final last = _s.lastBackup;
    final pending = _s.pendingUploads.length;
    return CardBox(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
                color: const Color(0xFF2B3A55), borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.cloud_outlined, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Google Drive', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
              const SizedBox(height: 2),
              Text(
                _checkingAccount
                    ? 'Checking…'
                    : linked
                        ? 'Linked · $_email'
                        : 'Not linked',
                style: TextStyle(fontSize: 12, color: linked ? C.ok : C.muted),
              ),
            ]),
          ),
          if (!_checkingAccount)
            linked
                ? TextButton(onPressed: _unlink, child: const Text('Unlink'))
                : FilledButton(
                    onPressed: _linking ? null : _link,
                    style: FilledButton.styleFrom(
                        backgroundColor: C.accent, foregroundColor: C.onAccent),
                    child: Text(_linking ? 'Linking…' : 'Link'),
                  ),
        ]),
        if (linked) ...[
          const Divider(height: 24, color: C.line),
          _switch(
            'Back up automatically',
            _s.backupEnabled
                ? 'Encrypted · ${last == null ? 'not backed up yet' : 'last backup ${DateFormat('HH:mm, d MMM').format(last)}'}'
                    '${pending > 0 ? ' · $pending waiting' : ''}'
                : 'Paused. New memories stay on this phone',
            _s.backupEnabled,
            (v) {
              setState(() => _s.backupEnabled = v);
              if (v) _vault.syncBackup();
            },
          ),
          _switch('Wi-Fi only', null, _s.wifiOnly, (v) => setState(() => _s.wifiOnly = v)),
          _switch('Include video', 'About 3 GB a year if you add video daily', _s.includeVideo,
              (v) => setState(() => _s.includeVideo = v)),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _syncing ? null : _backupNow,
              icon: const Icon(Icons.cloud_upload_outlined),
              label: Text(_syncing ? 'Backing up…' : 'Back up now'),
            ),
          ),
        ] else if (!_checkingAccount)
          const Padding(
            padding: EdgeInsets.only(top: 12, bottom: 8),
            child: Text('Your vault is only on this phone. Lose the phone, lose the vault.',
                style: TextStyle(color: C.danger, fontSize: 13)),
          ),
      ]),
    );
  }

  Widget _comingSoon(String name) => Opacity(
        opacity: 0.5,
        child: CardBox(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(children: [
            const Icon(Icons.cloud_outlined, size: 20, color: C.muted),
            const SizedBox(width: 14),
            Expanded(child: Text(name, style: const TextStyle(fontSize: 15))),
            const Text('Coming soon', style: small),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final sizes = _sizes;
    final total = sizes == null ? 0 : sizes.values.fold<int>(0, (a, b) => a + b);

    return AppPage(
      gap: 18,
      children: [
        const TopBar('Settings'),

        // ----- backup drives -----
        const Text('BACKUP DRIVES', style: label),
        const Text(
            'Memories are encrypted on this phone. The backup and the key that opens it live in a '
            'hidden folder in your own Google Drive that other apps can\'t see, so signing in on '
            'a new phone brings everything back.',
            style: TextStyle(fontSize: 13, color: C.muted, height: 1.45)),
        _driveCard(),
        _comingSoon('iCloud'),
        _comingSoon('Dropbox'),
        _comingSoon('OneDrive'),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => push(context, const BackupChoiceScreen(fromSettings: true))
                .then((_) => _refresh()),
            child: const Text('More backup options'),
          ),
        ),

        // ----- reminders -----
        const Text('REMINDERS', style: label),
        CardBox(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 6),
          child: Column(children: [
            _switch('Evening reminder', 'Skipped on days you have already sealed', _s.remindersOn,
                (v) => _setReminder(() => _s.remindersOn = v, turningOn: v)),
            if (_s.remindersOn)
              _timeRow('Time', _s.reminderHour, _s.reminderMinute, _s.setReminderTime),
            const Divider(color: C.line),
            _switch('Memory is ready', 'On the day a memory opens', _s.unlockAlertsOn,
                (v) => _setReminder(() => _s.unlockAlertsOn = v, turningOn: v)),
            if (_s.unlockAlertsOn)
              _timeRow('Time', _s.unlockAlertHour, _s.unlockAlertMinute, _s.setUnlockAlertTime),
            _switch('The evening before', '"Tomorrow, something from a year ago opens"',
                _s.dayBeforeOn, (v) => _setReminder(() => _s.dayBeforeOn = v, turningOn: v)),
          ]),
        ),
        const Text("Notifications never show what you wrote. You can switch off the reminder "
            'for a single line when you seal it.', style: small),

        // ----- privacy -----
        const Text('PRIVACY', style: label),
        CardBox(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 6),
          child: _switch('Block screenshots',
              'Hides your vault from screenshots, screen recording and the recent-apps view',
              _s.blockScreenshots, (v) {
            setState(() => _s.blockScreenshots = v);
            ScreenGuard.apply();
          }),
        ),

        // ----- your data -----
        const Text('YOUR DATA', style: label),
        CardBox(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Expanded(child: Text('On this phone', style: TextStyle(fontSize: 15))),
              Text(sizes == null ? '…' : _mb(total), style: const TextStyle(color: C.soft)),
            ]),
            if (sizes != null && total > 0) ...[
              const SizedBox(height: 8),
              Text(
                  '${_vault.entries.length} memories · Video ${_mb(sizes['video']!)} · '
                  'Photos ${_mb(sizes['photo']!)} · Voice ${_mb(sizes['audio']!)}',
                  style: small),
            ],
          ]),
        ),
        CardBox(
          onTap: _exporting ? null : _export,
          child: Row(children: [
            const Icon(Icons.download_outlined, color: C.accent),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_exporting ? 'Preparing export…' : 'Export everything',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
                const SizedBox(height: 2),
                const Text('All lines, voice, photos and video as a .zip, sealed ones included',
                    style: small),
              ]),
            ),
          ]),
        ),
        CardBox(
          onTap: _makingBook ? null : _yearBook,
          child: Row(children: [
            const Icon(Icons.menu_book_outlined, color: C.accent),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_makingBook ? 'Making your book…' : 'Year in review',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
                const SizedBox(height: 2),
                const Text('Every opened memory as a printable PDF book. Sealed ones stay sealed.',
                    style: small),
              ]),
            ),
          ]),
        ),
        CardBox(
          onTap: _adChoices,
          child: const Row(children: [
            Icon(Icons.privacy_tip_outlined, color: C.accent),
            SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Ad privacy choices', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
                SizedBox(height: 2),
                Text('Ads only appear if you choose to watch one', style: small),
              ]),
            ),
          ]),
        ),

        // ----- testing -----
        if (kShowTestTools) ...[
          const Text('TESTING', style: label),
          CardBox(
            color: C.warmCard,
            border: C.warmLine,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text(
                  'Fill the vault with about 15 months of made-up lines, including two '
                  'that unlock today. Test memories are text only.',
                  style: TextStyle(fontSize: 13, color: C.soft, height: 1.45)),
              const SizedBox(height: 12),
              SecondaryButton('Add test memories', icon: Icons.science_outlined, onPressed: _addTestData),
              if (_vault.testEntryCount > 0) ...[
                const SizedBox(height: 10),
                SecondaryButton('Remove ${_vault.testEntryCount} test memories',
                    icon: Icons.delete_sweep_outlined, onPressed: _removeTestData),
              ],
            ]),
          ),
        ],
      ],
      bottom: [
        SecondaryButton('Delete my vault for good', color: const Color(0xFF8A4A4A), onPressed: _delete),
      ],
    );
  }
}
