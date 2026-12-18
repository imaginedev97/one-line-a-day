import 'package:flutter/services.dart';

import 'settings.dart';

/// Android: stops screenshots, screen recording and the recent-apps preview
/// from showing the vault. Switched on once the vault is open; the splash and
/// setup screens stay normal. (iPhone has no equivalent setting.)
class ScreenGuard {
  static const _channel = MethodChannel('one_line_a_day/screen');

  static Future<void> apply() async {
    try {
      await _channel.invokeMethod('secure', {'on': Settings.instance.blockScreenshots});
    } catch (_) {
      // not available (iPhone, or native part missing)
    }
  }
}
