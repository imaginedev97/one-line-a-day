import 'dart:math';

/// Memory tiles: a 3×3 grid lights up a pattern, the player repeats it.
/// Each round adds one tile. Everyone gets the same pattern on the same day.
class MemoryGame {
  static const gridSize = 9;
  static const startLength = 3;
  static const maxLength = 20;

  /// The day's tile order, the same on every phone for a given date.
  static List<int> dailySequence(String day) {
    var seed = 17;
    for (final c in day.codeUnits) {
      seed = (seed * 31 + c) & 0x7fffffff;
    }
    final rnd = Random(seed);
    final out = <int>[];
    while (out.length < maxLength) {
      final next = rnd.nextInt(gridSize);
      if (out.isNotEmpty && out.last == next) continue; // no instant repeats
      out.add(next);
    }
    return out;
  }

  static String describe(int score) => score == 1 ? '1 tile' : '$score tiles';
}
