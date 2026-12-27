import 'dart:math';

import 'package:embelia/features/health/check_ins.dart';

/// A question someone can answer about themselves with one tap a day. Only
/// gentle habits: never more exercise, less food or anything about medicine.
enum Mystery {
  coffee('Does late tea or coffee cost you sleep?',
      'Tea or coffee after 2 pm yesterday?', 'Late tea or coffee', 'None late'),
  phone('Does your phone in bed cost you sleep?', 'Phone in bed last night?',
      'Phone in bed', 'No phone'),
  dinner('Does a late dinner cost you sleep?', 'Dinner after 9 pm yesterday?',
      'Late dinner', 'Earlier dinner'),
  daylight('Does morning daylight lift your mood?',
      'Outside yesterday morning?', 'Morning outside', 'Morning inside',
      lifts: true),
  talk('Does a good talk lift your mood?',
      'A good talk with someone yesterday?', 'Good talk', 'No good talk',
      lifts: true);

  const Mystery(this.title, this.question, this.yes, this.no,
      {this.lifts = false});
  final String title;
  final String question;

  /// What days are called on which the answer was yes, or no.
  final String yes, no;

  /// Whether it is thought to lift the mood, rather than cost sleep.
  final bool lifts;

  num? measure(CheckIn c) => lifts ? c.mood : c.sleep;

  String say(double average) => lifts
      ? '${average.toStringAsFixed(1)} of 5'
      : '${average.toStringAsFixed(1)} h';
}

enum Ending { likely, cleared, open }

/// How a case ended. The averages are null for a kind of day that never came.
typedef Verdict = ({Ending ending, double? yes, double? no});

class CaseFile {
  const CaseFile(this.mystery, this.clues);
  final Mystery mystery;

  /// The answers by local date.
  final Map<String, bool> clues;

  static const needed = 21;

  /// The first [needed] answers from days whose sleep or mood is known, oldest
  /// first. Missed days don't matter, the case just takes longer.
  List<(bool, num)> usable(CheckIns checkIns) => [
        for (final day in clues.keys.toList()..sort())
          if (checkIns.byDay[day] case final c?)
            if (mystery.measure(c) case final value?) (clues[day]!, value)
      ].take(needed).toList();

  /// Null until all clues are in.
  ///
  /// "Likely" takes a difference of at least half an hour or half a mood step
  /// that is also twice its standard error. "Cleared" takes numbers that rule
  /// out a difference of a whole hour or step. Everything else stays open, which
  /// three weeks of one person's days often do.
  Verdict? verdict(CheckIns checkIns) {
    final all = usable(checkIns);
    if (all.length < needed) return null;
    final yes = [
      for (final (y, v) in all)
        if (y) v
    ];
    final no = [
      for (final (y, v) in all)
        if (!y) v
    ];
    double? mean(List<num> v) =>
        v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
    final (a, b) = (mean(yes), mean(no));
    var ending = Ending.open;
    if (yes.length >= 5 && no.length >= 5) {
      double spread(List<num> v, double m) =>
          v.map((x) => pow(x - m, 2)).reduce((a, b) => a + b) /
          (v.length - 1) /
          v.length;
      final gap = mystery.lifts ? a! - b! : b! - a!;
      final error = sqrt(spread(yes, a) + spread(no, b));
      if (gap >= 0.5 && gap >= 2 * error) {
        ending = Ending.likely;
      } else if (gap + 2 * error < 1) {
        ending = Ending.cleared;
      }
    }
    return (ending: ending, yes: a, no: b);
  }
}

/// The cases in a user's record.
class Cases {
  const Cases(this.files, {this.open});

  final Map<Mystery, CaseFile> files;

  /// The one being worked on, or just closed. Null if none was picked.
  final CaseFile? open;

  static const field = 'cases';
  static const openField = 'openCase';

  factory Cases.from(Map<String, dynamic> answers) {
    final saved = answers[field];
    final files = {
      for (final m in Mystery.values)
        if (saved is Map && saved[m.name] is Map)
          m: CaseFile(m, {
            for (final MapEntry(:key, :value) in (saved[m.name] as Map).entries)
              if (value is bool) '$key': value
          })
    };
    final open =
        Mystery.values.where((m) => m.name == answers[openField]).firstOrNull;
    return Cases(files,
        open: open == null ? null : files[open] ?? CaseFile(open, const {}));
  }
}
