import 'dart:io';

import 'package:http/http.dart' as http;

/// Stops people opening sealed memories early by changing the phone's clock.
///
/// When the app opens it asks a server for the real time, then counts forward
/// with a stopwatch that ignores the phone's clock. Unlock decisions only use
/// this verified time. If the phone is offline, sealed memories simply wait
/// until it's back online.
class TrustedClock {
  TrustedClock._();
  static final TrustedClock instance = TrustedClock._();

  DateTime? _serverTimeAtSync;
  final Stopwatch _sinceSync = Stopwatch();

  bool get isVerified => _serverTimeAtSync != null;

  /// Verified time in the phone's local time zone, or null if not verified.
  DateTime? get now =>
      _serverTimeAtSync == null ? null : _serverTimeAtSync!.add(_sinceSync.elapsed).toLocal();

  Future<bool> sync() async {
    for (final url in const ['https://www.google.com', 'https://www.cloudflare.com']) {
      try {
        final res = await http.head(Uri.parse(url)).timeout(const Duration(seconds: 6));
        final date = res.headers['date'];
        if (date == null) continue;
        _serverTimeAtSync = HttpDate.parse(date).toUtc();
        _sinceSync
          ..reset()
          ..start();
        return true;
      } catch (_) {
        // try the next one
      }
    }
    return false;
  }
}
