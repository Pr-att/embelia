import 'package:embelia/features/tasks/score_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only a streak that just ended can be saved', () {
    int savable(int stored, String? last) => ScoreEngine.savableStreak(
        stored: stored, lastActiveDate: last, now: DateTime(2026, 3, 10, 8));
    expect(savable(6, '2026-03-10'), 0);
    expect(savable(6, '2026-03-09'), 0); // Still alive.
    expect(savable(6, '2026-03-08'), 6);
    expect(savable(6, '2026-03-07'), 6);
    expect(savable(6, '2026-03-06'), 0); // Too long ago.
    expect(savable(1, '2026-03-08'), 0);
    expect(savable(6, null), 0);
  });

  // A fixed "now" so all time-relative records are deterministic. Local noon
  // keeps day-boundary math away from midnight edges.
  final now = DateTime(2026, 6, 19, 12, 0);
  test('only tasks left undone on an earlier day are missed', () {
    TaskRecord due(DateTime at, [TaskStatus status = TaskStatus.active]) =>
        TaskRecord(
            taskName: 't',
            taskTotalTime: 1,
            createdAt: 0,
            dueAt: at.millisecondsSinceEpoch,
            status: status);
    bool missed(TaskRecord t) => ScoreEngine.isMissed(t, now: now);
    expect(missed(due(DateTime(2026, 6, 18, 23, 59, 59))), isTrue);
    expect(missed(due(DateTime(2026, 6, 19, 0, 0))), isFalse); // late, not lost
    expect(missed(due(DateTime(2026, 6, 20))), isFalse);
    expect(missed(due(DateTime(2026, 6, 1), TaskStatus.completed)), isFalse);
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

    test(
        'late completion: reduced but positive xp/coins; streak still advances',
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
