import 'dart:math';

import 'package:embelia/utils/apple_health.dart';
import 'package:embelia/utils/check_ins.dart';
import 'package:embelia/utils/health_score.dart';
import 'package:embelia/utils/notification_service.dart';
import 'package:embelia/utils/score_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import 'health_score_test.dart' show healthy;

/// Check-ins on the days up to [now], newest first, as Firestore returns them.
Map<String, dynamic> checkIns(DateTime now, List<(num, int, int)> days) => {
      CheckIns.field: {
        for (final (i, (sleep, minutes, mood)) in days.indexed)
          ScoreEngine.localDateString(
                  DateTime(now.year, now.month, now.day - i)):
              CheckIns.toMap(
                  (sleep: sleep.toDouble(), minutes: minutes, mood: mood)),
      }
    };

void main() {
  final now = DateTime(2026, 3, 2, 9);
  HealthScore score(Map<String, dynamic> extra) =>
      HealthScore.from({...healthy, ...extra}, now: now)!;

  test('four recent days replace the questionnaire guess', () {
    expect(score(checkIns(now, List.filled(3, (5, 0, 3)))).total, 100);
    final real = score(checkIns(now, List.filled(4, (5, 15, 3))));
    expect(real.parts[0].points, 40);
    expect(real.parts[0].answer, contains('from your last week'));
    expect(real.parts[1].answer, startsWith('105 minutes'));
    // A week later those days no longer count.
    final later = HealthScore.from(
        {...healthy, ...checkIns(now, List.filled(7, (5, 0, 3)))},
        now: now.add(const Duration(days: 7)));
    expect(later!.total, 100);
  });

  test('damaged records are skipped', () {
    final c = CheckIns.from({
      CheckIns.field: {
        '2026-03-02': 'x',
        '2026-03-01': {'sleep': 7}
      }
    });
    expect(c.byDay['2026-03-02'], isNull);
    expect(c.byDay['2026-03-01'], (sleep: 7.0, minutes: null, mood: null));
    expect(CheckIns.from(const {}).week(now), (sleep: null, minutes: null));
  });

  test('Apple Health fills gaps but never overrules the user', () {
    final c = CheckIns.from({
      CheckIns.field: {
        '2026-03-01': {'sleep': 6, 'minutes': 0, 'mood': 2},
        '2026-02-28': {'mood': 4},
      }
    });
    const phone = (sleep: 7.5, minutes: 40, mood: null);
    final filled = c.missing({
      '2026-03-02': phone, // Today: the check-in asks about it.
      '2026-03-01': phone,
      '2026-02-28': phone,
      '2026-02-27': phone,
    }, now);
    expect(filled, {
      '2026-02-28': (sleep: 7.5, minutes: 40, mood: 4),
      '2026-02-27': phone,
    });
    // Nothing to save the second time.
    final again = CheckIns({...c.byDay, ...filled});
    expect(again.missing({'2026-02-27': phone}, now), isEmpty);
  });

  test('sleep and activity count separately', () {
    // A phone without a watch knows activity but not sleep.
    final days = {
      for (var i = 1; i < 6; i++) '2026-02-2${i + 3}': {'minutes': 10}
    };
    final s = score({CheckIns.field: days});
    expect(s.parts[0].answer, '8 hours a night');
    expect(s.parts[1].answer, '70 minutes a week, from your last week');
  });

  test('Apple Health is asked about the right hours', () {
    final t = AppleHealth.times(DateTime(2026, 3, 1))
        .map((ms) => DateTime.fromMillisecondsSinceEpoch(ms.toInt()))
        .toList();
    expect(t, [
      DateTime(2026, 2, 28, 18),
      DateTime(2026, 3, 1, 14),
      DateTime(2026, 2, 28),
      DateTime(2026, 3, 1),
    ]);
    expect(AppleHealth.fromPhone(const {}), isNull);
    expect(AppleHealth.fromPhone(const {'sleep': 7.26, 'minutes': 0}),
        (sleep: 7.3, minutes: 0, mood: null));
  });

  test('finds a real pattern', () {
    final c = CheckIns.from(checkIns(now, [
      for (var i = 0; i < 14; i++) i.isEven ? (8, 0, 4 + i % 4 ~/ 2) : (5, 0, 2)
    ]));
    expect(c.pattern(now), contains('7 or more hours'));
  });

  test('rarely sees a pattern in random days', () {
    final random = Random(1);
    var found = 0;
    for (var person = 0; person < 1000; person++) {
      final c = CheckIns.from(checkIns(now, [
        for (var i = 0; i < 30; i++)
          (4 + random.nextInt(6), 15 * random.nextInt(5), 1 + random.nextInt(5))
      ]));
      if (c.pattern(now) != null) found++;
    }
    printOnFailure('$found of 1000');
    expect(found, lessThan(20));
  });

  test('reminders are always in the future and never at night', () {
    for (final r in Reminder.values) {
      for (final h in r.hours) {
        expect(h, inInclusiveRange(9, 21));
        final at = NotificationServices.next(h, now);
        expect(at.isAfter(now), isTrue);
        expect(at.hour, h);
        expect(at.difference(now).inHours, lessThanOrEqualTo(24));
      }
    }
  });
}
