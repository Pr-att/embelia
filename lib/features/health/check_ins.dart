import 'dart:math';

import 'package:embelia/features/tasks/score_engine.dart';

/// What moods 1 to 5 are called.
const moodNames = ['Rough', 'Low', 'Okay', 'Good', 'Great'];

/// One morning: last night's [sleep] in hours, yesterday's active [minutes], and
/// [mood] from 1 (rough) to 5 (great). Days filled in from the phone's health app have no
/// mood, and can lack sleep or minutes.
typedef CheckIn = ({double? sleep, int? minutes, int? mood});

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
          if (value is Map && value.values.any((v) => v is num))
            '$key': (
              sleep: _number(value['sleep'])?.toDouble(),
              minutes: _number(value['minutes'])?.toInt(),
              mood: _number(value['mood'])?.toInt(),
            ),
    });
  }

  /// Only the sleep and activity the user entered by hand, which are stored a
  /// second time under `typed`. Health app data written over a day, even by an
  /// older version of the app, then can't pass for them. Check-ins from before
  /// this don't say, so they are left out.
  factory CheckIns.typedIn(Map<String, dynamic> answers) {
    final saved = answers[field];
    return CheckIns.from({
      if (saved is Map)
        field: {
          for (final MapEntry(:key, :value) in saved.entries)
            if (value case {'typed': final Map typed})
              key: {...typed, 'mood': value['mood']}
        }
    });
  }

  static num? _number(Object? v) => v is num ? v : null;

  static Map<String, num> toMap(CheckIn c) => {
        if (c.sleep case final v?) 'sleep': v,
        if (c.minutes case final v?) 'minutes': v,
        if (c.mood case final v?) 'mood': v,
      };

  /// The days before [now]'s that [measured] knows more about than we do. What
  /// the user entered always wins. Today is left for the check-in itself, since
  /// the night may not be over.
  Map<String, CheckIn> missing(Map<String, CheckIn> measured, DateTime now) => {
        for (final MapEntry(key: day, value: m) in measured.entries)
          if (day != ScoreEngine.localDateString(now))
            if ((
              sleep: byDay[day]?.sleep ?? m.sleep,
              minutes: byDay[day]?.minutes ?? m.minutes,
              mood: byDay[day]?.mood,
            )
                case final filled when filled != byDay[day])
              day: filled
      };

  /// The [stored] streak, last active on [active], with the check-ins since. A
  /// check-in is stored before its streak, so closing the app in between leaves
  /// days that still have to count. Only the user's own check-ins have a mood.
  (int, String?) streak(int stored, String? active) {
    for (final day in byDay.keys.toList()..sort()) {
      if (byDay[day]!.mood == null || active == null) continue;
      if (day.compareTo(active) <= 0) continue;
      stored = ScoreEngine.updateStreak(
          current: stored, lastActiveDate: active, now: DateTime.parse(day));
      active = day;
    }
    return (stored, active);
  }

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

  /// Average sleep and a week's active minutes. Each is null with too few days.
  ({double? sleep, int? minutes}) week(DateTime now) {
    final c = _recent(7, now);
    double? average(num? Function(CheckIn) of) {
      final known = c.map(of).nonNulls;
      if (known.length < needed) return null;
      return known.reduce((a, b) => a + b) / known.length;
    }

    final sleep = average((d) => d.sleep);
    final minutes = average((d) => d.minutes);
    return (
      sleep: sleep == null ? null : (sleep * 10).round() / 10,
      minutes: minutes == null ? null : (minutes * 7).round(),
    );
  }

  /// Something that goes with this person's better days, or null when the
  /// difference could easily be chance. It learns only from their own days.
  String? pattern(DateTime now) {
    final days = _recent(60, now);
    if (_better(days, (d) => d.sleep, 7)) {
      return 'So far, you tend to feel better after 7 or more hours of sleep.';
    }
    if (_better(days, (d) => d.minutes, 30)) {
      return 'So far, you tend to feel better the day after 30 active minutes.';
    }
    return null;
  }

  /// Whether mood is clearly higher on days with [of] at [from] or more: at
  /// least half a step, and three standard errors (Welch), with five days on each side.
  static bool _better(List<CheckIn> days, num? Function(CheckIn) of, num from) {
    final yes = <int>[];
    final no = <int>[];
    for (final d in days) {
      if ((of(d), d.mood) case (final value?, final mood?)) {
        (value >= from ? yes : no).add(mood);
      }
    }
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
