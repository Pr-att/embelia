import 'dart:math';

import 'package:embelia/features/cases/cases.dart';
import 'package:embelia/features/health/check_ins.dart';
import 'package:embelia/features/health/streak.dart';
import 'package:flutter_test/flutter_test.dart';

/// A case with one clue a day and that night's sleep. The mood is always 3.
(CaseFile, CheckIns) file(List<(bool, double?)> days,
    [Mystery mystery = Mystery.coffee]) {
  String day(int i) => dayKey(DateTime(2026, 1, 1 + i));
  return (
    CaseFile(mystery, {for (final (i, d) in days.indexed) day(i): d.$1}),
    CheckIns({
      for (final (i, d) in days.indexed)
        day(i): (sleep: d.$2, minutes: 0, mood: 3)
    })
  );
}

Ending? ending(List<(bool, double?)> days) {
  final (f, c) = file(days);
  return f.verdict(c)?.ending;
}

void main() {
  test('needs 21 days with a known night, however long that takes', () {
    final (f, c) = file([
      for (var i = 0; i < 25; i++) (i.isEven, i < 5 ? null : 7),
    ]);
    expect(f.usable(c), hasLength(20));
    expect(f.verdict(c), isNull);
    expect(ending([for (var i = 0; i < 21; i++) (i.isEven, 7)]), isNotNull);
  });

  test('a clear difference is a likely link, the right way round only', () {
    expect(
        ending([
          for (var i = 0; i < 21; i++)
            (i.isEven, i.isEven ? 5.5 + i % 3 / 2 : 7.5)
        ]),
        Ending.likely);
    // Longer nights after coffee: then coffee costs no sleep.
    expect(
        ending([
          for (var i = 0; i < 21; i++)
            (i.isEven, i.isEven ? 8 : 6.5 + i % 3 / 2)
        ]),
        Ending.cleared);
  });

  test('the same nights either way clear it', () {
    expect(ending([for (var i = 0; i < 21; i++) (i.isEven, 7 + i % 3 / 4)]),
        Ending.cleared);
  });

  test('stays open with too few days of one kind', () {
    expect(ending([for (var i = 0; i < 21; i++) (i < 4, i < 4 ? 4 : 8)]),
        Ending.open);
    final (f, c) = file([for (var i = 0; i < 21; i++) (false, 7)]);
    expect(f.verdict(c), (ending: Ending.open, yes: null, no: 7.0));
  });

  test('mood cases look at the mood', () {
    final (f, c) =
        file([for (var i = 0; i < 21; i++) (i.isEven, null)], Mystery.talk);
    expect(f.verdict(c), (ending: Ending.cleared, yes: 3.0, no: 3.0));
  });

  test('rarely finds a link where there is none', () {
    final random = Random(1);
    final found = {for (final e in Ending.values) e: 0};
    for (var person = 0; person < 2000; person++) {
      final e = ending([
        for (var i = 0; i < 21; i++)
          (random.nextBool(), (5 + random.nextInt(5)).toDouble())
      ])!;
      found[e] = found[e]! + 1;
    }
    printOnFailure('$found');
    expect(found[Ending.likely], lessThan(100)); // 5 percent.
  });

  test('damaged records are skipped', () {
    final cases = Cases.from({
      'openCase': 'nonsense',
      'cases': {
        'coffee': {'2026-01-01': true, '2026-01-02': 'x'},
        'phone': 4,
      }
    });
    expect(cases.open, isNull);
    expect(cases.files.keys, [Mystery.coffee]);
    expect(cases.files[Mystery.coffee]!.clues, {'2026-01-01': true});
    expect(Cases.from({'openCase': 'talk'}).open!.clues, isEmpty);
  });
}
