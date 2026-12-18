import 'package:flutter_test/flutter_test.dart';
import 'package:one_line_a_day/game/memory_game.dart';
import 'package:one_line_a_day/models/entry.dart';

void main() {
  test('same day gives the same pattern on every phone', () {
    expect(MemoryGame.dailySequence('2026-12-18'), MemoryGame.dailySequence('2026-12-18'));
  });

  test('patterns are locked: updates must never change an old day', () {
    expect(MemoryGame.dailySequence('2026-12-18'),
        [0, 8, 3, 5, 0, 3, 6, 3, 7, 8, 2, 3, 0, 6, 3, 8, 2, 7, 1, 6]);
    expect(MemoryGame.extraSequence('2026-12-18'),
        [0, 7, 5, 8, 5, 2, 1, 0, 3, 4, 6, 0, 4, 5, 4, 8, 0, 7, 4, 0]);
  });

  test('the extra go has a different pattern from the daily one', () {
    expect(MemoryGame.extraSequence('2026-12-18'), isNot(MemoryGame.dailySequence('2026-12-18')));
  });

  test('different days give different patterns', () {
    expect(MemoryGame.dailySequence('2026-12-18'), isNot(MemoryGame.dailySequence('2026-12-19')));
  });

  test('pattern is long enough, on the grid, and never repeats a tile twice in a row', () {
    final s = MemoryGame.dailySequence('2027-01-01');
    expect(s.length, MemoryGame.maxLength);
    expect(s.every((t) => t >= 0 && t < MemoryGame.gridSize), isTrue);
    for (var i = 1; i < s.length; i++) {
      expect(s[i], isNot(s[i - 1]));
    }
  });

  test('game score survives a save and load', () {
    final e = Entry(id: 'x', createdAt: DateTime(2026, 12, 18), day: '2026-12-18', text: 'hi')
      ..gameScore = 7;
    expect(Entry.fromJson(e.toJson()).gameScore, 7);
  });
}
