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

  /// "A memory is ready" alerts on the day a memory opens.
  bool get unlockAlertsOn => _p.getBool('unlock_alerts_on') ?? true;
  set unlockAlertsOn(bool v) => _p.setBool('unlock_alerts_on', v);

  int get unlockAlertHour => _p.getInt('unlock_alert_hour') ?? 9;
  int get unlockAlertMinute => _p.getInt('unlock_alert_minute') ?? 0;
  Future<void> setUnlockAlertTime(int hour, int minute) async {
    await _p.setInt('unlock_alert_hour', hour);
    await _p.setInt('unlock_alert_minute', minute);
  }

  /// "Tomorrow, something from a year ago opens."
  bool get dayBeforeOn => _p.getBool('day_before_on') ?? true;
  set dayBeforeOn(bool v) => _p.setBool('day_before_on', v);

  /// After the first seal, sealing is press-and-hold instead of a pop-up.
  bool get sealedOnce => _p.getBool('sealed_once') ?? false;
  set sealedOnce(bool v) => _p.setBool('sealed_once', v);

  /// The vault key has reached Google Drive (needed to restore on a new phone).
  bool get keyBackedUp => _p.getBool('key_backed_up') ?? false;
  set keyBackedUp(bool v) => _p.setBool('key_backed_up', v);

  bool get twoStepTipShown => _p.getBool('two_step_tip') ?? false;
  set twoStepTipShown(bool v) => _p.setBool('two_step_tip', v);

  bool get onboardingSeen => _p.getBool('onboarding_seen') ?? false;
  set onboardingSeen(bool v) => _p.setBool('onboarding_seen', v);

  /// Hide the vault from screenshots and the recent-apps preview (Android).
  bool get blockScreenshots => _p.getBool('block_screenshots') ?? true;
  set blockScreenshots(bool v) => _p.setBool('block_screenshots', v);

  /// Today's game: "yyyy-MM-dd:<score>" or "yyyy-MM-dd:skip". One go per day.
  String? get gameLog => _p.getString('game_log');
  set gameLog(String? v) => v == null ? _p.remove('game_log') : _p.setString('game_log', v);

  /// Extra game plays unlocked by video today: "yyyy-MM-dd:count".
  String? get gameAdLog => _p.getString('game_ad_log');
  set gameAdLog(String? v) => v == null ? _p.remove('game_ad_log') : _p.setString('game_ad_log', v);

  /// Ad unlocks used per day: "yyyy-MM-dd:count".
  String? get adUnlockLog => _p.getString('ad_unlock_log');
  set adUnlockLog(String? v) =>
      v == null ? _p.remove('ad_unlock_log') : _p.setString('ad_unlock_log', v);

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
