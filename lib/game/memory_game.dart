/// Memory tiles: a 3×3 grid lights up a pattern, the player repeats it.
/// Each round adds one tile. Everyone gets the same pattern on the same day.
///
/// Patterns come from our own tiny random generator (FNV-1a hash of the
/// date, then mulberry32), not Dart's built-in one, so a date's pattern can
/// never change after an app or Flutter update. test/game_test.dart locks
/// known patterns in place.
class MemoryGame {
  static const gridSize = 9;
  static const startLength = 3;
  static const maxLength = 20;

  /// Today's free go.
  static List<int> dailySequence(String day) => sequence(day);

  /// The extra go (unlocked by a video): a fresh pattern, the same for
  /// everyone who unlocks it that day.
  static List<int> extraSequence(String day) => sequence('$day-extra');

  static const _mask = 0xffffffff;
  static int _imul(int a, int b) => (a * b) & _mask;

  static List<int> sequence(String key) {
    // FNV-1a hash of the key → 32-bit seed
    var h = 2166136261;
    for (final c in key.codeUnits) {
      h ^= c;
      h = (h * 16777619) & _mask;
    }
    var state = h;
    int next() {
      // mulberry32
      state = (state + 0x6D2B79F5) & _mask;
      var t = state;
      t = _imul(t ^ (t >>> 15), t | 1);
      t ^= (t + _imul(t ^ (t >>> 7), t | 61)) & _mask;
      return (t ^ (t >>> 14)) & _mask;
    }

    final out = <int>[];
    while (out.length < maxLength) {
      final tile = next() % gridSize;
      if (out.isNotEmpty && out.last == tile) continue; // no instant repeats
      out.add(tile);
    }
    return out;
  }

  static String describe(int score) => score == 1 ? '1 tile' : '$score tiles';
}
