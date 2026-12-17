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

  /// True if the phone has a fingerprint (or face) enrolled.
  static Future<bool> biometricsReady() async {
    try {
      if (!await _auth.isDeviceSupported()) return false;
      if (!await _auth.canCheckBiometrics) return false;
      return (await _auth.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Fingerprint only: no fallback to the phone's PIN, so someone who knows
  /// your phone PIN still can't open the vault.
  static Future<bool> check(String reason) => AppLockGuard.run(() async {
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
