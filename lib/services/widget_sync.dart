import 'dart:io';

import 'package:flutter/services.dart';

import '../models/entry.dart';
import 'trusted_clock.dart';
import 'vault_service.dart';

/// Keeps the Android home screen widget up to date. Sends only dates and a
/// count (never any text), see setup/android/OneLineWidget.kt.
class WidgetSync {
  static const _channel = MethodChannel('one_line_a_day/biometric_guard');

  static Future<void> update() async {
    if (!Platform.isAndroid) return;
    try {
      final vault = VaultService.instance;
      final entries = vault.entries;
      final today = dayKey(DateTime.now());
      final sealedDays = entries.map((e) => e.day).where((d) => d.compareTo(today) <= 0).toList()
        ..sort();
      final now = TrustedClock.instance.now ?? DateTime.now();
      final upcoming = entries
          .where((e) => e.isOpenAt(now) != true && !e.unlockAt.isBefore(DateTime(now.year, now.month, now.day)))
          .map((e) => e.unlockAt)
          .toList()
        ..sort();
      await _channel.invokeMethod('updateWidget', {
        'lastSealedDay': sealedDays.isEmpty ? '' : sealedDays.last,
        'streak': vault.streak(),
        'nextUnlockDay': upcoming.isEmpty ? '' : dayKey(upcoming.first),
      });
    } catch (_) {
      // widget is optional
    }
  }

  /// After deleting the vault: an empty widget.
  static Future<void> clear() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('updateWidget', {'lastSealedDay': '', 'streak': 0, 'nextUnlockDay': ''});
    } catch (_) {}
  }
}
