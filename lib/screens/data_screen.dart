import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../config.dart';
import '../main.dart';
import '../services/auth.dart';
import '../services/drive_backup.dart';
import '../services/reminders.dart';
import '../services/settings.dart';
import '../services/vault_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'backup_choice_screen.dart';
import 'splash_screen.dart';

class DataScreen extends StatefulWidget {
  const DataScreen({super.key});

  @override
  State<DataScreen> createState() => _DataScreenState();
}

class _DataScreenState extends State<DataScreen> {
  final _vault = VaultService.instance;
  final _s = Settings.instance;
  Map<String, int>? _sizes;
  bool _exporting = false;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final sizes = await _vault.storageBytes();
    if (mounted) setState(() => _sizes = sizes);
  }

  String _mb(int bytes) => bytes >= 1 << 30
      ? '${(bytes / (1 << 30)).toStringAsFixed(1)} GB'
      : '${(bytes / (1 << 20)).toStringAsFixed(1)} MB';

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

  Future<void> _toggleReminders(bool on) async {
    if (on && !await Reminders.instance.requestPermission()) {
      if (mounted) toast(context, "Notifications are off for this app in your phone's settings.");
      return;
    }
    setState(() => _s.remindersOn = on);
    await Reminders.instance.refresh(_vault.entries);
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _s.reminderHour, minute: _s.reminderMinute),
    );
    if (t == null) return;
    await _s.setReminderTime(t.hour, t.minute);
    await Reminders.instance.refresh(_vault.entries);
    if (mounted) setState(() {});
  }

  Future<void> _addTestData() async {
    final n = await _vault.addTestEntries();
    await _refresh();
    if (mounted) {
      setState(() {});
      toast(context, 'Added $n test memories. Two of them unlock today.');
    }
  }

  Future<void> _removeTestData() async {
    final n = await _vault.removeTestEntries();
    await _refresh();
    if (mounted) {
      setState(() {});
      toast(context, 'Removed $n test memories. Your real ones are untouched.');
    }
  }

  Future<void> _export() async {
    if (!await Auth.check('Confirm to export your memories')) return;
    setState(() => _exporting = true);
    try {
      final zip = await _vault.exportZip();
      await AppLockGuard.run(() => Share.shareXFiles([XFile(zip.path)],
          subject: 'One Line a Day export', text: 'My One Line a Day memories'));
      zip.delete().ignore();
    } catch (e) {
      if (mounted) toast(context, 'Export failed: $e');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _delete() async {
    final ctrl = TextEditingController();
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          backgroundColor: C.card,
          title: const Text('Delete your vault for good?'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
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
    ctrl.dispose();
    if (go != true) return;
    if (!await Auth.check('Confirm to delete your vault')) return;
    await _vault.deleteEverything();
    if (mounted) goTo(context, const SplashScreen());
  }

  @override
  Widget build(BuildContext context) {
    final sizes = _sizes;
    final total = sizes == null ? 0 : sizes.values.fold<int>(0, (a, b) => a + b);
    final drive = _s.backup == BackupProvider.googleDrive;
    final last = _s.lastBackup;

    return AppPage(
      gap: 22,
      children: [
        const TopBar('Your data'),
        const Text(
            "Everything lives on this phone. Only an encrypted copy goes to your own cloud, and we can't read it.",
            style: body),
        const Text('STORAGE', style: label),
        CardBox(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Expanded(child: Text('On this phone', style: TextStyle(fontSize: 15))),
              Text(sizes == null ? '…' : _mb(total), style: const TextStyle(color: C.soft)),
            ]),
            if (sizes != null && total > 0) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  height: 8,
                  child: Row(children: [
                    for (final (kind, colour) in const [
                      ('video', C.accent),
                      ('photo', Color(0xFF8FB8FF)),
                      ('audio', C.soft),
                      ('text', C.faint),
                    ])
                      if ((sizes[kind] ?? 0) > 0)
                        Expanded(
                            flex: (sizes[kind]! * 1000 ~/ total).clamp(1, 1000),
                            child: Container(color: colour)),
                  ]),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                  'Video ${_mb(sizes['video']!)} · Photos ${_mb(sizes['photo']!)} · Voice ${_mb(sizes['audio']!)}',
                  style: small),
            ],
            const Divider(height: 28, color: C.line),
            if (drive) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Back up to Google Drive'),
                subtitle: Text(
                  _s.backupEnabled
                      ? 'Encrypted · ${last == null ? 'not backed up yet' : 'last backup ${DateFormat('HH:mm, d MMM').format(last)}'}'
                          '${DriveBackup.instance.accountEmail == null ? '' : '\n${DriveBackup.instance.accountEmail}'}'
                      : 'Off · only on this phone',
                  style: small,
                ),
                value: _s.backupEnabled,
                activeColor: C.onAccent,
                activeTrackColor: C.accent,
                onChanged: (v) {
                  setState(() => _s.backupEnabled = v);
                  if (v) _vault.syncBackup();
                },
              ),
              if (_s.backupEnabled)
                TextButton.icon(
                  onPressed: _syncing ? null : _backupNow,
                  icon: const Icon(Icons.cloud_upload_outlined),
                  label: Text(_syncing ? 'Backing up…' : 'Back up now'),
                ),
            ] else
              const Text('Backup is off. Your vault is only on this phone.',
                  style: TextStyle(color: C.danger)),
            TextButton(
              onPressed: () => push(context, const BackupChoiceScreen(fromSettings: true))
                  .then((_) => setState(() {})),
              child: const Text('Change where backups go'),
            ),
          ]),
        ),
        const Text('REMINDERS', style: label),
        CardBox(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 6),
          child: Column(children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Evening reminder'),
              subtitle: const Text('Skipped on days you have already sealed', style: small),
              value: _s.remindersOn,
              activeColor: C.onAccent,
              activeTrackColor: C.accent,
              onChanged: _toggleReminders,
            ),
            if (_s.remindersOn)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Time'),
                trailing: Text(
                    TimeOfDay(hour: _s.reminderHour, minute: _s.reminderMinute).format(context),
                    style: const TextStyle(color: C.accent, fontSize: 15, fontWeight: FontWeight.w600)),
                onTap: _pickTime,
              ),
          ]),
        ),
        const Text('TAKE IT WITH YOU', style: label),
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
                const Text('All lines, voice, photos and video as a .zip', style: small),
              ]),
            ),
          ]),
        ),
        const Text('Exports include sealed entries, after a fingerprint check.', style: small),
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
