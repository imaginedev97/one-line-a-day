import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/entry.dart';
import 'settings.dart';

/// Local notifications only: nothing goes through a server, and the text
/// never includes what the user wrote.
///
/// * Evening reminder: "One line for today?" at the chosen time, skipped
///   once today is sealed. Planned as single alerts for the next 30 days
///   (renewed every time the app opens), so clock changes like summer time
///   are always right.
/// * Unlock alerts: 9:00 on the day a memory opens.
class Reminders {
  Reminders._();
  static final Reminders instance = Reminders._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  /// Automated tests only: skips the permission prompt they can't answer.
  static bool disabled = false;

  static const _dailyBaseId = 1;
  static const _dailyCount = 30;
  static const _unlockBaseId = 1000;
  static const _maxUnlockAlerts = 30; // iOS allows 64 pending in total

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'reminders',
      'Reminders',
      channelDescription: 'Evening nudge and memories that are ready to open',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    ),
    iOS: DarwinNotificationDetails(),
  );

  Future<void> init() async {
    try {
      tzdata.initializeTimeZones();
      // Times are worked out from the phone's own clock and passed as exact
      // moments (UTC), so no time-zone lookup is needed.
      await _plugin.initialize(const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ));
      _ready = true;
    } catch (_) {
      _ready = false; // the app works fine without notifications
    }
  }

  /// Asks the user. Returns true if allowed (or nothing to ask).
  Future<bool> requestPermission() async {
    if (!_ready || disabled) return false;
    final android = await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    final ios = await _plugin
        .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, sound: true, badge: false);
    return (android ?? true) && (ios ?? true);
  }

  /// The given local wall-clock time on [day], as an exact moment.
  tz.TZDateTime _at(DateTime day, int hour, int minute) =>
      tz.TZDateTime.from(DateTime(day.year, day.month, day.day, hour, minute), tz.UTC);

  Future<void> _schedule(int id, String title, String body, tz.TZDateTime when) {
    return _plugin.zonedSchedule(
      id,
      title,
      body,
      when,
      _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  /// Call on unlock and after sealing. Re-plans everything.
  Future<void> refresh(List<Entry> entries) async {
    if (!_ready || disabled) return;
    try {
      for (var i = 0; i < _dailyCount; i++) {
        await _plugin.cancel(_dailyBaseId + i);
      }
      for (var i = 0; i < _maxUnlockAlerts; i++) {
        await _plugin.cancel(_unlockBaseId + i);
      }
      final s = Settings.instance;
      if (!s.remindersOn) return;

      // Evening reminders for the next 30 days, skipping today if sealed.
      final now = tz.TZDateTime.now(tz.UTC);
      final today = DateTime.now();
      final sealedToday = entries.any((e) => e.day == dayKey(today));
      var id = _dailyBaseId;
      for (var d = 0; d < _dailyCount && id < _dailyBaseId + _dailyCount; d++) {
        if (d == 0 && sealedToday) continue;
        final when = _at(DateTime(today.year, today.month, today.day + d), s.reminderHour,
            s.reminderMinute);
        if (!when.isAfter(now)) continue;
        await _schedule(id++, 'One line for today?', 'Takes 30 seconds. Seal it before midnight.',
            when);
      }

      // Unlock alerts for the next memories to open (one per day).
      final days = entries
          .map((e) => e.unlockAt)
          .map((d) => DateTime(d.year, d.month, d.day))
          .where((d) => _at(d, 9, 0).isAfter(now))
          .toSet()
          .toList()
        ..sort();
      for (var i = 0; i < days.length && i < _maxUnlockAlerts; i++) {
        await _schedule(_unlockBaseId + i, 'A memory is ready',
            'Something you sealed a year ago opens today.', _at(days[i], 9, 0));
      }
    } catch (_) {
      // never let notifications break the app
    }
  }

  Future<void> cancelAll() async {
    if (_ready) await _plugin.cancelAll();
  }
}
