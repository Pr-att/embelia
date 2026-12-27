import 'package:embelia/features/health/check_ins.dart';
import 'package:embelia/features/health/progress.dart';
import 'package:embelia/features/tasks/score_engine.dart';
import 'package:flutter_test/flutter_test.dart';

/// Made-up days up to today, with a week missing in the middle.
Map<String, dynamic> month([int days = 30]) {
  final now = DateTime.now();
  final checkIns = <String, Map<String, num>>{};
  final scores = <String, num>{};
  for (var i = 0; i < days; i++) {
    if (i >= 12 && i < 19) continue;
    final day =
        ScoreEngine.localDateString(DateTime(now.year, now.month, now.day - i));
    checkIns[day] = CheckIns.toMap((
      sleep: 6 + (i * 7 % 5) / 2,
      minutes: i * 13 % 70,
      mood: 1 + (i * 3 + 3) % 5
    ));
    scores[day] = 78 - i ~/ 3 * 2;
  }
  return {CheckIns.field: checkIns, Track.scoresField: scores};
}

void main() {
  final now = DateTime(2026, 3, 10, 8);
  final answers = {
    Track.scoresField: {
      '2026-03-10': 70,
      '2026-03-01': 64,
      '2026-01-01': 10, // Too long ago.
      '2026-03-05': 'x',
    },
    CheckIns.field: {
      '2026-03-10': {'sleep': 7.5, 'mood': 4},
      '2026-03-09': {'minutes': 0},
    },
  };

  test('only real days are drawn', () {
    expect(Track.score.points(answers, now),
        [(ago: 9, value: 64.0), (ago: 0, value: 70.0)]);
    expect(Track.sleep.points(answers, now), [(ago: 0, value: 7.5)]);
    // Resting is a value, not a gap.
    expect(Track.active.points(answers, now), [(ago: 1, value: 0.0)]);
    for (final t in Track.values) {
      expect(t.points(const {}, now), isEmpty);
    }
  });

  test('the summary says what changed', () {
    expect(Track.score.summary(Track.score.points(answers, now)),
        'Up 6 in 9 days.');
    expect(Track.score.summary([(ago: 3, value: 60), (ago: 0, value: 55)]),
        'Down 5 in 3 days.');
    expect(Track.sleep.summary([(ago: 1, value: 7), (ago: 0, value: 8)]),
        'Average 7.5 hours over 2 days.');
    expect(Track.sleep.summary([(ago: 0, value: 8)]), isNull);
  });
}
