import 'package:embelia/features/health/streak.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 3, 30, 0, 30); // Clocks change around here.
  int after(int current, String? last) =>
      StreakMath.after(current: current, last: last, now: now);
  int still(int current, String? last) =>
      StreakMath.stillAt(current: current, last: last, now: now);

  test('counts each day once and forgives a single missed one', () {
    expect(after(0, null), 1);
    expect(after(5, '2026-03-30'), 5);
    expect(after(0, '2026-03-30'), 1);
    expect(after(5, '2026-03-29'), 6);
    expect(after(5, '2026-03-28'), 6);
    expect(after(5, '2026-03-27'), 1);
    expect(after(5, '2026-04-02'), 5); // The phone's clock went back.
    expect(after(5, 'rubbish'), 5);
  });

  test('ends only after two missed days', () {
    expect(still(5, '2026-03-30'), 5);
    expect(still(5, '2026-03-28'), 5);
    expect(still(5, '2026-03-27'), 0);
    expect(still(5, null), 5);
  });

  test('days are written the same everywhere', () {
    expect(dayKey(DateTime(2026, 3, 5, 23, 59)), '2026-03-05');
  });
}
