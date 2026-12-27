import 'dart:math';

import 'score_engine.dart';

/// One morning's answers: last night's [sleep] in hours, yesterday's active
/// [minutes], and [mood] now from 1 (rough) to 5 (great).
typedef CheckIn = ({double sleep, int minutes, int mood});

/// The user's daily check-ins, and what can honestly be said from them.
class CheckIns {
  const CheckIns(this.byDay);

  /// Keyed by local date, yyyy-MM-dd.
  final Map<String, CheckIn> byDay;

  /// Where they live in the user's record.
  // ponytail: a map inside the user's document, about 20 KB a year against a
  // 1 MB limit. Move to a subcollection if anyone checks in for decades.
  static const field = 'checkIns';

  /// How many of the last seven days it takes to stand for a week.
  static const needed = 4;

  factory CheckIns.from(Map<String, dynamic> answers) {
    final saved = answers[field];
    return CheckIns({
      if (saved is Map)
        for (final MapEntry(:key, :value) in saved.entries)
          if (value
              case {
                'sleep': final num sleep,
                'minutes': final num minutes,
                'mood': final num mood
              })
            '$key': (
              sleep: sleep.toDouble(),
              minutes: minutes.toInt(),
              mood: mood.toInt()
            ),
    });
  }

  static Map<String, num> toMap(CheckIn c) =>
      {'sleep': c.sleep, 'minutes': c.minutes, 'mood': c.mood};

  CheckIn? on(DateTime day) => byDay[ScoreEngine.localDateString(day)];

  /// The last [count] days, oldest first, ending today.
  List<(DateTime, CheckIn?)> last(int count, DateTime now) => [
        for (var i = count - 1; i >= 0; i--)
          () {
            final day = DateTime(now.year, now.month, now.day - i);
            return (day, on(day));
          }()
      ];

  List<CheckIn> _recent(int days, DateTime now) => [
        for (final (_, c) in last(days, now))
          if (c != null) c
      ];

  /// Average sleep and a week's active minutes, or null with too few days.
  ({double sleep, int minutes})? week(DateTime now) {
    final c = _recent(7, now);
    if (c.length < needed) return null;
    final sleep = c.map((d) => d.sleep).reduce((a, b) => a + b) / c.length;
    final minutes = c.map((d) => d.minutes).reduce((a, b) => a + b) / c.length;
    return (
      sleep: (sleep * 10).round() / 10,
      minutes: (minutes * 7).round(),
    );
  }

  /// Something that goes with this person's better days, or null when the
  /// difference could easily be chance. It learns only from their own days.
  String? pattern(DateTime now) {
    final days = _recent(60, now);
    if (_better(days, (d) => d.sleep >= 7)) {
      return 'So far, you tend to feel better after 7 or more hours of sleep.';
    }
    if (_better(days, (d) => d.minutes >= 30)) {
      return 'So far, you tend to feel better the day after 30 active minutes.';
    }
    return null;
  }

  /// Whether mood is clearly higher on days that pass [test]: at least half a
  /// step, and three standard errors (Welch), with five days on each side.
  static bool _better(List<CheckIn> days, bool Function(CheckIn) test) {
    final yes = [
      for (final d in days)
        if (test(d)) d.mood
    ];
    final no = [
      for (final d in days)
        if (!test(d)) d.mood
    ];
    if (yes.length < 5 || no.length < 5) return false;
    double mean(List<int> v) => v.reduce((a, b) => a + b) / v.length;
    double error(List<int> v) {
      final m = mean(v);
      return v.map((x) => pow(x - m, 2)).reduce((a, b) => a + b) /
          (v.length - 1) /
          v.length;
    }

    final gap = mean(yes) - mean(no);
    return gap >= 0.5 && gap >= 3 * sqrt(error(yes) + error(no));
  }
}
