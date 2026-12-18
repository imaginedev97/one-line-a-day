import 'package:flutter_test/flutter_test.dart';
import 'package:one_line_a_day/game/memory_game.dart';
import 'package:one_line_a_day/models/entry.dart';

void main() {
  test('same day gives the same pattern on every phone', () {
    expect(MemoryGame.dailySequence('2026-12-18'), MemoryGame.dailySequence('2026-12-18'));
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
