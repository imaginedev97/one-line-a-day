import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// Set while the app intentionally leaves the foreground (camera, Google
/// sign-in, fingerprint prompt, share sheet) so it doesn't lock itself.
class AppLockGuard {
  static int _suspended = 0;
  static bool get isSuspended => _suspended > 0;

  static Future<T> run<T>(Future<T> Function() action) async {
    _suspended++;
    try {
      return await action();
    } finally {
      // let the "resumed" event arrive before re-arming the lock
      await Future<void>.delayed(const Duration(milliseconds: 600));
      _suspended--;
    }
  }
}

class Auth {
  static final _auth = LocalAuthentication();

  /// Automated tests only (emulators have no fingerprint). Never set in the app.
  static Future<bool> Function(String reason)? debugOverride;
  static bool? debugBiometricsReady;

  /// True if the phone has a fingerprint (or face) enrolled.
  static Future<bool> biometricsReady() async {
    if (debugBiometricsReady != null) return debugBiometricsReady!;
    try {
      if (!await _auth.isDeviceSupported()) return false;
      if (!await _auth.canCheckBiometrics) return false;
      return (await _auth.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// The phone's PIN / pattern / password only (never a fingerprint), used
  /// after a new fingerprint was added. Android: the system PIN screen.
  /// iPhone has no PIN-only check, so it uses the normal device check.
  static Future<bool> confirmPhonePin(String reason) async {
    if (debugOverride != null) return debugOverride!(reason);
    return AppLockGuard.run(() async {
      try {
        final r = await const MethodChannel('one_line_a_day/biometric_guard')
            .invokeMethod<bool>('confirmCredential', {'reason': reason});
        return r ?? false;
      } on MissingPluginException {
        // fall through to the device check
      } on PlatformException {
        // fall through
      }
      try {
        return await _auth.authenticate(
          localizedReason: reason,
          options: const AuthenticationOptions(biometricOnly: false, stickyAuth: true),
        );
      } catch (_) {
        return false;
      }
    });
  }

  /// Fingerprint only: no fallback to the phone's PIN, so someone who knows
  /// your phone PIN still can't open the vault.
  static Future<bool> check(String reason) => debugOverride != null
      ? debugOverride!(reason)
      : AppLockGuard.run(() async {
        try {
          return await _auth.authenticate(
            localizedReason: reason,
            options: const AuthenticationOptions(biometricOnly: true, stickyAuth: true),
          );
        } catch (_) {
          return false;
        }
      });
}
