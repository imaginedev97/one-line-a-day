import 'package:shared_preferences/shared_preferences.dart';

enum BackupProvider { googleDrive, phoneOnly }

/// Small, non-secret preferences. Nothing personal is stored here.
class Settings {
  Settings._();
  static final Settings instance = Settings._();

  late SharedPreferences _p;

  Future<void> load() async => _p = await SharedPreferences.getInstance();

  bool get setupDone => _p.getBool('setup_done') ?? false;
  set setupDone(bool v) => _p.setBool('setup_done', v);

  BackupProvider get backup =>
      _p.getString('backup') == 'phone' ? BackupProvider.phoneOnly : BackupProvider.googleDrive;
  set backup(BackupProvider v) =>
      _p.setString('backup', v == BackupProvider.phoneOnly ? 'phone' : 'drive');

  bool get backupEnabled => _p.getBool('backup_enabled') ?? true;
  set backupEnabled(bool v) => _p.setBool('backup_enabled', v);

  bool get wifiOnly => _p.getBool('wifi_only') ?? true;
  set wifiOnly(bool v) => _p.setBool('wifi_only', v);

  bool get includeVideo => _p.getBool('include_video') ?? false;
  set includeVideo(bool v) => _p.setBool('include_video', v);

  bool get remindersOn => _p.getBool('reminders_on') ?? true;
  set remindersOn(bool v) => _p.setBool('reminders_on', v);

  int get reminderHour => _p.getInt('reminder_hour') ?? 21;
  int get reminderMinute => _p.getInt('reminder_minute') ?? 0;
  Future<void> setReminderTime(int hour, int minute) async {
    await _p.setInt('reminder_hour', hour);
    await _p.setInt('reminder_minute', minute);
  }

  DateTime? get lastBackup {
    final ms = _p.getInt('last_backup_ms');
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  set lastBackup(DateTime? v) => v == null
      ? _p.remove('last_backup_ms')
      : _p.setInt('last_backup_ms', v.millisecondsSinceEpoch);

  /// Files waiting to be uploaded (e.g. we were on mobile data).
  Set<String> get pendingUploads => (_p.getStringList('pending_uploads') ?? []).toSet();
  set pendingUploads(Set<String> v) => _p.setStringList('pending_uploads', v.toList());

  Future<void> clearAll() => _p.clear();
}
