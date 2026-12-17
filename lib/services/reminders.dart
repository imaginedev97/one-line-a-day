import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/entry.dart';
import 'settings.dart';

/// Local notifications only: nothing goes through a server, and the text
/// never includes what the user wrote.
///
/// * Evening reminder: "One line for today?" at the chosen time, skipped
///   once today is sealed.
/// * Unlock alerts: 9:00 on the day a memory opens.
class Reminders {
  Reminders._();
  static final Reminders instance = Reminders._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const _dailyId = 1;
  static const _unlockBaseId = 1000;
  static const _maxUnlockAlerts = 40; // iOS allows 64 pending in total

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
      try {
        final name = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(name));
      } catch (_) {
        tz.setLocalLocation(tz.getLocation('Europe/London'));
      }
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
    if (!_ready) return false;
    final android = await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    final ios = await _plugin
        .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, sound: true, badge: false);
    return (android ?? true) && (ios ?? true);
  }

  tz.TZDateTime _at(DateTime day, int hour, int minute) =>
      tz.TZDateTime(tz.local, day.year, day.month, day.day, hour, minute);

  Future<void> _schedule(int id, String title, String body, tz.TZDateTime when,
      {DateTimeComponents? repeat}) {
    return _plugin.zonedSchedule(
      id,
      title,
      body,
      when,
      _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: repeat,
    );
  }

  /// Call on unlock and after sealing. Re-plans everything.
  Future<void> refresh(List<Entry> entries) async {
    if (!_ready) return;
    try {
      await _plugin.cancel(_dailyId);
      for (var i = 0; i < _maxUnlockAlerts; i++) {
        await _plugin.cancel(_unlockBaseId + i);
      }
      final s = Settings.instance;
      if (!s.remindersOn) return;

      // Evening reminder, starting tomorrow if today is already sealed.
      final now = tz.TZDateTime.now(tz.local);
      final sealedToday = entries.any((e) => e.day == dayKey(DateTime.now()));
      var next = _at(now, s.reminderHour, s.reminderMinute);
      if (sealedToday || !next.isAfter(now)) next = next.add(const Duration(days: 1));
      await _schedule(_dailyId, 'One line for today?', 'Takes 30 seconds. Seal it before midnight.',
          next,
          repeat: DateTimeComponents.time);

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
