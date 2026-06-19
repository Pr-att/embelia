import 'package:embelia/utils/score_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // A fixed "now" so all time-relative records are deterministic. Local noon
  // keeps day-boundary math away from midnight edges.
  final now = DateTime(2026, 6, 19, 12, 0);
  const dayMs = 86400000;

  int agoMs(num days) =>
      now.millisecondsSinceEpoch - (days * dayMs).round();
  int aheadMs(num days) =>
      now.millisecondsSinceEpoch + (days * dayMs).round();

  // Convenience builder; defaults make a valid in-window completed-on-time task.
  TaskRecord rec({
    TaskStatus status = TaskStatus.completed,
    int? completedAt,
    required int dueAt,
    bool? onTime,
  }) =>
      TaskRecord(
        taskName: 't',
        taskTotalTime: 1.0,
        createdAt: agoMs(20),
        dueAt: dueAt,
        status: status,
        completedAt: completedAt,
        onTime: onTime,
      );

  group('wellnessScore — bounded saturating nudge', () {
    test('adherence 1.0 adds the full +maxAdherenceBonus', () {
      expect(ScoreEngine.wellnessScore(70, 1.0), 78);
    });

    test('adherence 0.5 is neutral (no nudge)', () {
      expect(ScoreEngine.wellnessScore(70, 0.5), 70);
    });

    test('adherence 0.0 subtracts the full bonus', () {
      expect(ScoreEngine.wellnessScore(70, 0.0), 62);
    });

    test('can never exceed 100', () {
      expect(ScoreEngine.wellnessScore(98, 1.0), 100);
      expect(ScoreEngine.wellnessScore(100, 1.0), 100);
    });

    test('can never drop below 0', () {
      expect(ScoreEngine.wellnessScore(3, 0.0), 0);
      expect(ScoreEngine.wellnessScore(0, 0.0), 0);
    });

    test('grind is bounded: perfect adherence only adds the cap, not 100', () {
      expect(ScoreEngine.wellnessScore(50, 1.0), 58);
      expect(ScoreEngine.wellnessScore(50, 1.0),
          lessThanOrEqualTo(50 + ScoreEngine.maxAdherenceBonus));
    });

    test('out-of-range adherence is clamped to preserve the ±8 invariant', () {
      expect(ScoreEngine.wellnessScore(70, 5.0), 78);
      expect(ScoreEngine.wellnessScore(70, -5.0), 62);
    });
  });

  group('adherence — completedOnTime / scheduled over the window', () {
    test('no history → 0.0', () {
      expect(ScoreEngine.adherence([], now: now), 0.0);
    });

    test('all completed on time → 1.0', () {
      final history = [
        rec(completedAt: agoMs(1), dueAt: agoMs(1) + 3600000, onTime: true),
        rec(completedAt: agoMs(2), dueAt: agoMs(2) + 3600000, onTime: true),
        rec(completedAt: agoMs(3), dueAt: agoMs(3) + 3600000, onTime: true),
      ];
      expect(ScoreEngine.adherence(history, now: now), 1.0);
    });

    test('mix of on-time, late, and missed → ratio of on-time', () {
      final history = [
        rec(completedAt: agoMs(1), dueAt: agoMs(1) + 3600000, onTime: true),
        rec(completedAt: agoMs(2), dueAt: agoMs(2) + 3600000, onTime: true),
        rec(completedAt: agoMs(3), dueAt: agoMs(4), onTime: false), // late
        rec(status: TaskStatus.missed, dueAt: agoMs(2)), // missed
      ];
      expect(ScoreEngine.adherence(history, now: now), 0.5);
    });

    test('completions outside the window are ignored', () {
      final history = [
        rec(completedAt: agoMs(30), dueAt: agoMs(30) + 3600000, onTime: true),
      ];
      expect(ScoreEngine.adherence(history, now: now), 0.0);
    });

    test('future-due active tasks are not yet scheduled (excluded)', () {
      final history = [
        rec(completedAt: agoMs(1), dueAt: agoMs(1) + 3600000, onTime: true),
        rec(status: TaskStatus.active, dueAt: aheadMs(2)), // not due yet
      ];
      expect(ScoreEngine.adherence(history, now: now), 1.0);
    });

    test('overdue (un-swept) active tasks count against adherence', () {
      final history = [
        rec(completedAt: agoMs(1), dueAt: agoMs(1) + 3600000, onTime: true),
        rec(status: TaskStatus.active, dueAt: agoMs(1)), // overdue, not swept
      ];
      expect(ScoreEngine.adherence(history, now: now), 0.5);
    });

    test('windowDays parameter is respected', () {
      final history = [
        rec(completedAt: agoMs(10), dueAt: agoMs(10) + 3600000, onTime: true),
      ];
      expect(ScoreEngine.adherence(history, now: now, windowDays: 7), 0.0);
      expect(ScoreEngine.adherence(history, now: now, windowDays: 14), 1.0);
    });

    test('all in-window tasks missed → 0.0 via the ratio, not the empty guard',
        () {
      final history = [
        rec(status: TaskStatus.missed, dueAt: agoMs(2)),
        rec(status: TaskStatus.missed, dueAt: agoMs(3)),
      ];
      // Distinct from the empty-history 0.0: this one is scheduled>0 and must
      // drive the wellness penalty branch.
      expect(ScoreEngine.adherence(history, now: now), 0.0);
      expect(ScoreEngine.wellnessFromHistory(70, history, now: now), 62);
    });

    test('on-time is derived from completedAt vs dueAt when the flag is absent',
        () {
      // Legacy/migrated docs carry no onTime flag — the engine must derive it.
      expect(
        ScoreEngine.adherence(
            [rec(completedAt: agoMs(2), dueAt: agoMs(1), onTime: null)],
            now: now),
        1.0,
      );
      expect(
        ScoreEngine.adherence(
            [rec(completedAt: agoMs(1), dueAt: agoMs(2), onTime: null)],
            now: now),
        0.0,
      );
    });

    test('a completion exactly at its due moment is on time (<=)', () {
      final t = agoMs(1);
      expect(
        ScoreEngine.adherence(
            [rec(completedAt: t, dueAt: t, onTime: null)],
            now: now),
        1.0,
      );
    });
  });

  group('adherence — window boundaries', () {
    test('a task decided exactly at now is in-window', () {
      final h = [
        rec(status: TaskStatus.missed, dueAt: now.millisecondsSinceEpoch),
      ];
      // scheduled==1, on-time==0 → penalised, not neutral.
      expect(ScoreEngine.wellnessFromHistory(70, h, now: now), 62);
    });

    test('a task decided exactly at the window-start edge is excluded', () {
      final h = [
        rec(
            status: TaskStatus.missed,
            dueAt: now.millisecondsSinceEpoch - 14 * dayMs),
      ];
      expect(ScoreEngine.wellnessFromHistory(70, h, now: now), 70); // neutral
      expect(ScoreEngine.adherence(h, now: now), 0.0);
    });
  });

  group('wellnessFromHistory — neutral when nothing is scheduled', () {
    test('empty history → assessment (NOT assessment - 8)', () {
      expect(ScoreEngine.wellnessFromHistory(70, [], now: now), 70);
    });

    test('only future-due tasks → still neutral', () {
      final history = [rec(status: TaskStatus.active, dueAt: aheadMs(2))];
      expect(ScoreEngine.wellnessFromHistory(70, history, now: now), 70);
    });

    test('perfect adherence nudges up by the cap', () {
      final history = [
        rec(completedAt: agoMs(1), dueAt: agoMs(1) + 3600000, onTime: true),
      ];
      expect(ScoreEngine.wellnessFromHistory(70, history, now: now), 78);
    });

    test('neutral result is still clamped to [0,100]', () {
      expect(ScoreEngine.wellnessFromHistory(150, [], now: now), 100);
      expect(ScoreEngine.wellnessFromHistory(-5, [], now: now), 0);
    });
  });

  group('xp & coins for completion', () {
    test('on-time rewards more than late', () {
      expect(ScoreEngine.xpForCompletion(onTime: true), 20);
      expect(ScoreEngine.xpForCompletion(onTime: false), 8);
      expect(ScoreEngine.coinsForCompletion(onTime: true), 10);
      expect(ScoreEngine.coinsForCompletion(onTime: false), 3);
    });
  });

  group('level curve and its inverse', () {
    test('level thresholds: L1@50, L2@200, L3@450', () {
      expect(ScoreEngine.levelForXp(0), 0);
      expect(ScoreEngine.levelForXp(49), 0);
      expect(ScoreEngine.levelForXp(50), 1);
      expect(ScoreEngine.levelForXp(199), 1);
      expect(ScoreEngine.levelForXp(200), 2);
      expect(ScoreEngine.levelForXp(449), 2);
      expect(ScoreEngine.levelForXp(450), 3);
    });

    test('negative xp clamps to level 0', () {
      expect(ScoreEngine.levelForXp(-10), 0);
    });

    test('xpForLevel gives the threshold for each level', () {
      expect(ScoreEngine.xpForLevel(0), 0);
      expect(ScoreEngine.xpForLevel(1), 50);
      expect(ScoreEngine.xpForLevel(2), 200);
      expect(ScoreEngine.xpForLevel(3), 450);
    });

    test('negative level clamps to 0 xp', () {
      expect(ScoreEngine.xpForLevel(-3), 0);
    });

    test('levelForXp is the inverse of xpForLevel at thresholds', () {
      for (var n = 0; n <= 6; n++) {
        expect(ScoreEngine.levelForXp(ScoreEngine.xpForLevel(n)), n);
      }
    });
  });

  group('updateStreak — recorded on a qualifying activity', () {
    test('first ever activity starts the streak at 1', () {
      expect(
        ScoreEngine.updateStreak(current: 0, lastActiveDate: null, now: now),
        1,
      );
    });

    test('a migrated streak with no lastActiveDate is preserved, not lost', () {
      expect(
        ScoreEngine.updateStreak(current: 3, lastActiveDate: null, now: now),
        3,
      );
    });

    test('second activity on the same day does not double-count', () {
      expect(
        ScoreEngine.updateStreak(
            current: 5, lastActiveDate: '2026-06-19', now: now),
        5,
      );
    });

    test('same-day activity with current 0 still floors the streak to 1', () {
      // e.g. streak was reset to 0 by streakAfterGap, then activity resumes.
      expect(
        ScoreEngine.updateStreak(
            current: 0, lastActiveDate: '2026-06-19', now: now),
        1,
      );
    });

    test('activity on the next day increments the streak', () {
      expect(
        ScoreEngine.updateStreak(
            current: 5, lastActiveDate: '2026-06-18', now: now),
        6,
      );
    });

    test('activity after a gap restarts the streak at 1', () {
      expect(
        ScoreEngine.updateStreak(
            current: 5, lastActiveDate: '2026-06-16', now: now),
        1,
      );
    });

    test('next-day increment is correct across a month boundary', () {
      final june1 = DateTime(2026, 6, 1, 9, 0);
      expect(
        ScoreEngine.updateStreak(
            current: 4, lastActiveDate: '2026-05-31', now: june1),
        5,
      );
    });

    test('gap is detected across a month boundary', () {
      final june1 = DateTime(2026, 6, 1, 9, 0);
      expect(
        ScoreEngine.updateStreak(
            current: 4, lastActiveDate: '2026-05-29', now: june1),
        1,
      );
    });
  });

  group('streakAfterGap — checked on app open, never increments', () {
    test('active today → unchanged', () {
      expect(
        ScoreEngine.streakAfterGap(
            current: 5, lastActiveDate: '2026-06-19', now: now),
        5,
      );
    });

    test('active yesterday → still alive (one-day grace), unchanged', () {
      expect(
        ScoreEngine.streakAfterGap(
            current: 5, lastActiveDate: '2026-06-18', now: now),
        5,
      );
    });

    test('two or more days idle → streak broken to 0', () {
      expect(
        ScoreEngine.streakAfterGap(
            current: 5, lastActiveDate: '2026-06-17', now: now),
        0,
      );
    });

    test('null lastActiveDate → preserved (no info to break on)', () {
      expect(
        ScoreEngine.streakAfterGap(current: 3, lastActiveDate: null, now: now),
        3,
      );
    });
  });

  group('malformed / out-of-range lastActiveDate is treated as no info', () {
    test('truly unparseable strings preserve the streak', () {
      expect(
        ScoreEngine.updateStreak(
            current: 4, lastActiveDate: 'garbage', now: now),
        4,
      );
      expect(
        ScoreEngine.updateStreak(
            current: 4, lastActiveDate: '2026-06', now: now),
        4,
      );
      expect(
        ScoreEngine.streakAfterGap(
            current: 4, lastActiveDate: 'x-y-z', now: now),
        4,
      );
    });

    test('out-of-range month/day are rejected, not silently rolled over', () {
      // month 0 would roll back to the previous year → would wrongly break.
      expect(
        ScoreEngine.streakAfterGap(
            current: 5, lastActiveDate: '2026-00-19', now: now),
        5,
      );
      // month 13 would roll forward into next year.
      expect(
        ScoreEngine.streakAfterGap(
            current: 5, lastActiveDate: '2026-13-01', now: now),
        5,
      );
      // Feb 30 would roll into March → would wrongly break.
      expect(
        ScoreEngine.updateStreak(
            current: 5, lastActiveDate: '2026-02-30', now: now),
        5,
      );
    });
  });

  group('localDateString — local yyyy-MM-dd, zero-padded', () {
    test('pads single-digit month and day', () {
      expect(ScoreEngine.localDateString(DateTime(2026, 6, 9)), '2026-06-09');
    });

    test('formats double-digit month and day', () {
      expect(ScoreEngine.localDateString(DateTime(2026, 12, 25)), '2026-12-25');
    });
  });

  group('completion — the award bundle (xp/coins/streak/level)', () {
    test('on-time completion: full xp/coins, first streak day, xp accrues', () {
      final o = ScoreEngine.completion(
        now: now,
        dueAtMs: now.millisecondsSinceEpoch + 3600000, // due in an hour
        currentXp: 0,
        currentStreak: 0,
        longestStreak: 0,
        lastActiveDate: null,
      );
      expect(o.onTime, true);
      expect(o.xpAward, 20);
      expect(o.coinsAward, 10);
      expect(o.newXp, 20);
      expect(o.newLevel, 0);
      expect(o.leveledUp, false);
      expect(o.newStreak, 1);
      expect(o.newLongestStreak, 1);
      expect(o.lastActiveDate, '2026-06-19');
    });

    test('completion exactly at the due moment is on time (<=)', () {
      final o = ScoreEngine.completion(
        now: now,
        dueAtMs: now.millisecondsSinceEpoch,
        currentXp: 0,
        currentStreak: 0,
        longestStreak: 0,
        lastActiveDate: null,
      );
      expect(o.onTime, true);
    });

    test('late completion: reduced but positive xp/coins; streak still advances',
        () {
      final o = ScoreEngine.completion(
        now: now,
        dueAtMs: now.millisecondsSinceEpoch - 3600000, // overdue by an hour
        currentXp: 10,
        currentStreak: 4,
        longestStreak: 4,
        lastActiveDate: '2026-06-18', // yesterday
      );
      expect(o.onTime, false);
      expect(o.xpAward, 8);
      expect(o.coinsAward, 3);
      expect(o.newXp, 18);
      // late no longer breaks the streak — it is day-based
      expect(o.newStreak, 5);
      expect(o.newLongestStreak, 5);
    });

    test('crossing an xp threshold flags a level-up', () {
      final o = ScoreEngine.completion(
        now: now,
        dueAtMs: now.millisecondsSinceEpoch + 1000,
        currentXp: 40, // level 0; +20 → 60 → level 1
        currentStreak: 0,
        longestStreak: 0,
        lastActiveDate: null,
      );
      expect(o.newXp, 60);
      expect(o.newLevel, 1);
      expect(o.leveledUp, true);
    });

    test('staying within a level does not flag a level-up', () {
      final o = ScoreEngine.completion(
        now: now,
        dueAtMs: now.millisecondsSinceEpoch - 1, // late, +8
        currentXp: 60, // level 1; +8 → 68 → still level 1
        currentStreak: 1,
        longestStreak: 1,
        lastActiveDate: '2026-06-18',
      );
      expect(o.newXp, 68);
      expect(o.newLevel, 1);
      expect(o.leveledUp, false);
    });

    test('longestStreak is preserved when the new streak is lower', () {
      final o = ScoreEngine.completion(
        now: now,
        dueAtMs: now.millisecondsSinceEpoch + 1000,
        currentXp: 0,
        currentStreak: 2,
        longestStreak: 9,
        lastActiveDate: '2026-06-18',
      );
      expect(o.newStreak, 3);
      expect(o.newLongestStreak, 9);
    });

    test('a same-day second completion does not double-count the streak', () {
      final o = ScoreEngine.completion(
        now: now,
        dueAtMs: now.millisecondsSinceEpoch + 1000,
        currentXp: 0,
        currentStreak: 5,
        longestStreak: 5,
        lastActiveDate: '2026-06-19',
      );
      expect(o.newStreak, 5);
    });
  });
}
