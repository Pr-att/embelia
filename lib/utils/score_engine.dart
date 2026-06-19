import 'dart:math';

import 'package:embelia/server/task_record.dart';

export 'package:embelia/server/task_record.dart' show TaskRecord, TaskStatus;

/// Pure scoring & gamification math. Static, side-effect free, and unit tested,
/// mirroring `HealthScore`. All Firestore orchestration lives in the cubit.
class ScoreEngine {
  ScoreEngine._();

  /// Most a behavioural nudge can move the wellness score in either direction.
  static const int maxAdherenceBonus = 8;

  static const int _dayMs = 86400000;

  // --- Wellness ------------------------------------------------------------

  /// Behaviour-nudged wellness score in `[0, 100]`.
  ///
  /// `assessment + round(maxAdherenceBonus * (2*adherence - 1))`, clamped.
  /// adherence 1.0 → +8, 0.5 → 0, 0.0 → -8. [adherence] is clamped to `[0, 1]`
  /// first, so the nudge can never exceed ±[maxAdherenceBonus]; the assessment
  /// always dominates.
  static int wellnessScore(int assessment, double adherence) {
    final adh = adherence.clamp(0.0, 1.0);
    final bonus = (maxAdherenceBonus * (2 * adh - 1)).round();
    return (assessment + bonus).clamp(0, 100);
  }

  /// [wellnessScore] over a task [history], but neutral (== assessment) when
  /// nothing is scheduled in the window — no tasks must not be read as bad
  /// adherence and penalise the score. Used by the UI ring.
  static int wellnessFromHistory(
    int assessment,
    List<TaskRecord> history, {
    required DateTime now,
    int windowDays = 14,
  }) {
    final scheduled =
        _scheduledCount(history, now: now, windowDays: windowDays);
    if (scheduled == 0) return assessment.clamp(0, 100);
    return wellnessScore(
        assessment, adherence(history, now: now, windowDays: windowDays));
  }

  // --- Adherence -----------------------------------------------------------

  /// Fraction of scheduled tasks completed on time over the trailing
  /// [windowDays], in `[0, 1]`. Returns 0.0 when nothing was scheduled
  /// (divide-by-zero guarded).
  ///
  /// A task is "scheduled in the window" once it is decided — completed (judged
  /// at [TaskRecord.completedAt]), missed, or overdue-but-not-yet-swept (both
  /// judged at [TaskRecord.dueAt]) — and that moment falls inside the window.
  static double adherence(
    List<TaskRecord> history, {
    required DateTime now,
    int windowDays = 14,
  }) {
    final nowMs = now.millisecondsSinceEpoch;
    final windowStartMs = nowMs - windowDays * _dayMs;

    var scheduled = 0;
    var onTime = 0;
    for (final t in history) {
      if (!_isScheduledInWindow(t, nowMs, windowStartMs)) continue;
      scheduled++;
      if (t.status == TaskStatus.completed && _wasOnTime(t)) onTime++;
    }
    if (scheduled == 0) return 0.0;
    return onTime / scheduled;
  }

  static int _scheduledCount(
    List<TaskRecord> history, {
    required DateTime now,
    int windowDays = 14,
  }) {
    final nowMs = now.millisecondsSinceEpoch;
    final windowStartMs = nowMs - windowDays * _dayMs;
    var count = 0;
    for (final t in history) {
      if (_isScheduledInWindow(t, nowMs, windowStartMs)) count++;
    }
    return count;
  }

  /// Whether [t] counts toward adherence: it must be decided and its decision
  /// moment must fall in `(windowStartMs, nowMs]`.
  static bool _isScheduledInWindow(TaskRecord t, int nowMs, int windowStartMs) {
    final int ref;
    switch (t.status) {
      case TaskStatus.completed:
        ref = t.completedAt ?? t.dueAt;
        break;
      case TaskStatus.missed:
        ref = t.dueAt;
        break;
      case TaskStatus.active:
        // Only an overdue active task is "decided" (effectively missed until a
        // sweep marks it); a future-due active task isn't scheduled yet.
        if (t.dueAt >= nowMs) return false;
        ref = t.dueAt;
        break;
    }
    return ref > windowStartMs && ref <= nowMs;
  }

  static bool _wasOnTime(TaskRecord t) {
    if (t.onTime != null) return t.onTime!;
    final completedAt = t.completedAt;
    return completedAt != null && completedAt <= t.dueAt;
  }

  // --- Completion ----------------------------------------------------------

  /// The full outcome of completing a task at [now] against its [dueAtMs], given
  /// the user's current streak state. Pure: the cubit applies these to Firestore
  /// (xp/coins via FieldValue.increment, streak fields written directly).
  ///
  /// On-time is `now <= dueAt` (real due date). xp/coins only grow — a late
  /// completion still awards the smaller amount, and because the streak is
  /// day-based it advances on any activity today rather than being broken by
  /// lateness.
  static CompletionOutcome completion({
    required DateTime now,
    required int dueAtMs,
    required int currentXp,
    required int currentStreak,
    required int longestStreak,
    required String? lastActiveDate,
  }) {
    final onTime = now.millisecondsSinceEpoch <= dueAtMs;
    final xpAward = xpForCompletion(onTime: onTime);
    final baseXp = currentXp < 0 ? 0 : currentXp;
    final newXp = baseXp + xpAward;
    final newLevel = levelForXp(newXp);
    final newStreak = updateStreak(
      current: currentStreak,
      lastActiveDate: lastActiveDate,
      now: now,
    );
    final newLongest = newStreak > longestStreak ? newStreak : longestStreak;
    return CompletionOutcome(
      onTime: onTime,
      xpAward: xpAward,
      coinsAward: coinsForCompletion(onTime: onTime),
      newXp: newXp,
      newLevel: newLevel,
      leveledUp: newLevel > levelForXp(baseXp),
      newStreak: newStreak,
      newLongestStreak: newLongest,
      lastActiveDate: localDateString(now),
    );
  }

  // --- XP / Coins / Levels -------------------------------------------------

  static int xpForCompletion({required bool onTime}) => onTime ? 20 : 8;

  static int coinsForCompletion({required bool onTime}) => onTime ? 10 : 3;

  /// Level for a given total [xp]: `floor(sqrt(xp / 50))`. L1@50, L2@200,
  /// L3@450. Negative xp clamps to level 0.
  static int levelForXp(int xp) {
    if (xp <= 0) return 0;
    return sqrt(xp / 50).floor();
  }

  /// Total xp required to reach [level]: `50 * level^2` — the inverse of
  /// [levelForXp] at each threshold, for progress bars. Negative → 0.
  static int xpForLevel(int level) {
    if (level <= 0) return 0;
    return 50 * level * level;
  }

  // --- Streak --------------------------------------------------------------

  /// New streak after a qualifying activity today, given the stored [current]
  /// streak and the [lastActiveDate] (`yyyy-MM-dd`, local).
  ///
  /// Same local day → unchanged (no double-count). Next day → +1. A gap of two
  /// or more days → restarts at 1. A null/unparseable [lastActiveDate]
  /// preserves [current] (or 1 for a brand-new user) rather than losing it.
  static int updateStreak({
    required int current,
    required String? lastActiveDate,
    required DateTime now,
  }) {
    final last = _parseLocalDate(lastActiveDate);
    if (last == null) return current > 0 ? current : 1;

    final diff = _dayFromLocal(now).difference(last).inDays;
    if (diff <= 0) return current > 0 ? current : 1; // same day (or skew)
    if (diff == 1) return current + 1; // consecutive day
    return 1; // gap → restart at today's activity
  }

  /// Streak after an idle gap, evaluated on app open (never increments).
  /// Breaks to 0 when today is more than one day past [lastActiveDate].
  static int streakAfterGap({
    required int current,
    required String? lastActiveDate,
    required DateTime now,
  }) {
    final last = _parseLocalDate(lastActiveDate);
    if (last == null) return current;
    final diff = _dayFromLocal(now).difference(last).inDays;
    return diff >= 2 ? 0 : current;
  }

  /// Local calendar date as `yyyy-MM-dd`. The canonical format for
  /// `lastActiveDate`, so writers and the streak math never disagree.
  static String localDateString(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// A date at UTC midnight built from [d]'s local Y/M/D — UTC has no DST, so
  /// `difference().inDays` between two such dates is always exact calendar days.
  static DateTime _dayFromLocal(DateTime d) =>
      DateTime.utc(d.year, d.month, d.day);

  static DateTime? _parseLocalDate(String? s) {
    if (s == null) return null;
    final parts = s.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    // DateTime.utc silently rolls over invalid components (Feb 30 → Mar 2),
    // which would resolve a corrupted date to the wrong day. Reject anything
    // that doesn't round-trip so it falls through to the "preserve" path.
    final date = DateTime.utc(y, m, d);
    if (date.year != y || date.month != m || date.day != d) return null;
    return date;
  }
}

/// Result of [ScoreEngine.completion]: what to apply when a task is completed.
class CompletionOutcome {
  final bool onTime;
  final int xpAward;
  final int coinsAward;

  /// xp after this completion (current + [xpAward]).
  final int newXp;

  /// Level for [newXp].
  final int newLevel;

  /// True if [newXp] crossed into a higher level than before — drives level-up
  /// feedback.
  final bool leveledUp;
  final int newStreak;
  final int newLongestStreak;
  final String lastActiveDate;

  const CompletionOutcome({
    required this.onTime,
    required this.xpAward,
    required this.coinsAward,
    required this.newXp,
    required this.newLevel,
    required this.leveledUp,
    required this.newStreak,
    required this.newLongestStreak,
    required this.lastActiveDate,
  });
}
