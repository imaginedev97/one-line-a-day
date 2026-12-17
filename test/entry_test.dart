import 'package:flutter_test/flutter_test.dart';
import 'package:one_line_a_day/models/entry.dart';

Entry _e(String day) => Entry(id: 'x', createdAt: DateTime.parse(day), day: day, text: 'hi');

void main() {
  test('opens on the same date next year', () {
    final e = _e('2026-12-17');
    expect(e.unlockAt, DateTime(2027, 12, 17));
    expect(e.isOpenAt(DateTime(2027, 12, 16, 23, 59)), isFalse);
    expect(e.isOpenAt(DateTime(2027, 12, 17)), isTrue);
  });

  test('stays shut when the time is not verified', () {
    expect(_e('2020-01-01').isOpenAt(null), isNull);
  });

  test('29 February opens on 1 March', () {
    expect(_e('2028-02-29').unlockAt, DateTime(2029, 3, 1));
  });

  test('breaking the seal waits 24 hours', () {
    final e = _e('2026-12-17')..breakRequestedAt = DateTime(2027, 1, 5, 9);
    expect(e.isOpenAt(DateTime(2027, 1, 6, 8, 59)), isFalse);
    expect(e.isOpenAt(DateTime(2027, 1, 6, 9)), isTrue);
  });

  test('survives a save and load', () {
    final e = _e('2026-12-17')..breakRequestedAt = DateTime(2027, 1, 5, 9);
    final back = Entry.fromJson(e.toJson());
    expect(back.day, e.day);
    expect(back.breakRequestedAt, e.breakRequestedAt);
  });

  test('dayKey pads numbers', () {
    expect(dayKey(DateTime(2027, 3, 4)), '2027-03-04');
  });
}
