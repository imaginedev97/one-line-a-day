import 'package:flutter/services.dart';

/// Detects when fingerprints (or faces) on the phone have changed since the
/// vault was set up. Native code: setup/android/MainActivity.kt and
/// setup/ios/AppDelegate.swift.
class BiometricGuard {
  static const _channel = MethodChannel('one_line_a_day/biometric_guard');

  static Future<String> _call(String method) async {
    try {
      return await _channel.invokeMethod<String>(method) ?? 'unsupported';
    } catch (_) {
      return 'unsupported'; // native part missing: fail open, fingerprint still required
    }
  }

  /// Remember the phone's current fingerprints.
  static Future<void> enroll() => _call('enroll');

  /// True only when we're sure fingerprints were added or changed.
  static Future<bool> changed() async => await _call('status') == 'changed';

  /// After a normal unlock: if nothing is remembered yet, remember now.
  static Future<void> ensureEnrolled() async {
    if (await _call('status') == 'missing') await enroll();
  }
}
