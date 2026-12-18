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
/// * Unlock alerts: at the chosen time (9:00) on the day a memory opens,
///   one per day however many open. Only for lines with "remind me" on.
/// * Day before: 19:00 the evening before a memory opens.
class Reminders {
  Reminders._();
  static final Reminders instance = Reminders._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  /// Automated tests only: skips the permission prompt they can't answer.
  static bool disabled = false;

  // iOS allows 64 pending notifications per app: 3 kinds × 20 = 60.
  static const _perKind = 20;
  static const _dailyBaseId = 1;
  static const _unlockBaseId = 1000;
  static const _dayBeforeBaseId = 2000;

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
      await _plugin.initialize(settings: const InitializationSettings(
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
      id: id,
      title: title,
      body: body,
      scheduledDate: when,
      notificationDetails: _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  /// Call on unlock, after sealing and after settings change. Re-plans everything.
  Future<void> refresh(List<Entry> entries) async {
    if (!_ready || disabled) return;
    try {
      for (final base in [_dailyBaseId, _unlockBaseId, _dayBeforeBaseId]) {
        for (var i = 0; i < _perKind; i++) {
          await _plugin.cancel(id: base + i);
        }
      }
      final s = Settings.instance;
      final now = tz.TZDateTime.now(tz.UTC);
      final today = DateTime.now();

      // Evening reminders for the next days, skipping today if sealed.
      if (s.remindersOn) {
        final sealedToday = entries.any((e) => e.day == dayKey(today));
        var id = _dailyBaseId;
        for (var d = 0; d < _perKind && id < _dailyBaseId + _perKind; d++) {
          if (d == 0 && sealedToday) continue;
          final when = _at(DateTime(today.year, today.month, today.day + d), s.reminderHour,
              s.reminderMinute);
          if (!when.isAfter(now)) continue;
          await _schedule(id++, 'One line for today?',
              'Takes 30 seconds. Seal it before midnight.', when);
        }
      }

      // Days when at least one memory (with "remind me" on) opens.
      final days = entries
          .where((e) => e.remind && !e.openedEarly)
          .map((e) => DateTime(e.unlockAt.year, e.unlockAt.month, e.unlockAt.day))
          .where((d) => !DateTime(d.year, d.month, d.day, 23, 59).isBefore(today))
          .toSet()
          .toList()
        ..sort();

      if (s.unlockAlertsOn) {
        var id = _unlockBaseId;
        for (final d in days) {
          if (id >= _unlockBaseId + _perKind) break;
          final when = _at(d, s.unlockAlertHour, s.unlockAlertMinute);
          if (!when.isAfter(now)) continue;
          final count = entries.where((e) => e.remind && dayKey(e.unlockAt) == dayKey(d)).length;
          await _schedule(id++, count > 1 ? '$count memories are ready' : 'A memory is ready',
              'Something you sealed opens today.', when);
        }
      }

      if (s.dayBeforeOn) {
        var id = _dayBeforeBaseId;
        for (final d in days) {
          if (id >= _dayBeforeBaseId + _perKind) break;
          final when = _at(DateTime(d.year, d.month, d.day - 1), 19, 0);
          if (!when.isAfter(now)) continue;
          await _schedule(id++, 'Tomorrow',
              'Something you sealed a year ago opens tomorrow.', when);
        }
      }
    } catch (_) {
      // never let notifications break the app
    }
  }

  /// How many notifications are waiting (for tests and diagnostics).
  Future<int> pendingCount() async {
    if (!_ready) return 0;
    return (await _plugin.pendingNotificationRequests()).length;
  }

  Future<void> cancelAll() async {
    if (_ready) await _plugin.cancelAll();
  }
}
