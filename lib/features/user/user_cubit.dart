import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:embelia/features/health/check_ins.dart';
import 'package:embelia/core/logger.dart';
import 'package:embelia/features/health/health_score.dart';
import 'package:embelia/features/health/heart_score.dart';
import 'package:embelia/features/health/progress.dart';
import 'package:embelia/features/tasks/score_engine.dart';
import 'package:embelia/features/account/auth_service.dart';
import 'package:embelia/features/user/user_record.dart';
import 'package:embelia/features/user/user_repository.dart';

part 'user_state.dart';

class UserCubit extends Cubit<UserState> {
  UserCubit(this._users, this._auth) : super(UserInitial());

  final UserRepository _users;
  final AuthService _auth;

  /// Only asked for once someone is signed in.
  String get _email => _auth.email!;

  /// The user's stored record, including their questionnaire answers.
  Map<String, dynamic> answers = {};

  /// Always worked out from [answers], so it can't drift from them.
  HealthScore? get health => HealthScore.from(answers);

  int prizeMoney = 0;
  int xp = 0;
  int currentStreak = 0;
  int longestStreak = 0;
  int lostStreak = 0;
  String? lastActiveDate;
  _LastCompletion? _lastCompletion;

  Streak get _days => (
        current: currentStreak,
        longest: longestStreak,
        lastActive: lastActiveDate
      );

  set _days(Streak days) {
    currentStreak = days.current;
    longestStreak = days.longest;
    lastActiveDate = days.lastActive;
  }

  /// Task doc ids with a completion in flight — blocks a double-tap from
  /// double-awarding before the first commit lands (the status guard only
  /// closes the window once the write is visible).
  final Set<String> _completing = {};

  /// Whether the health profile is finished. Creates the record of a brand-new
  /// user on the way. One read, because the opening screen waits for it.
  Future<bool> hasProfile() async {
    final stored = await _users.load(_email);
    if (stored == null) await _create();
    answers = stored ?? {};
    final ready = stored?['healthProfileCreated'] == true;
    await _auth.setProfileReady(ready);
    return ready;
  }

  /// Files unfinished tasks from earlier days as missed, then says whether the
  /// user needs fresh Gemini tasks: they have a health profile and nothing
  /// active. Without the filing, one ignored task would block new ones forever.
  /// Call after [init].
  Future<bool> needsTasks() async {
    if (!profileCreated) return false;
    final email = _email;
    // The phone's own list may lack tasks another phone already added.
    final tasks = await _users.serverTasks(email);
    if (tasks == null) return false;
    // Completed tasks are retained as history, so "no tasks" means no ACTIVE
    // tasks. Counted here (a missing status reads as active, so legacy docs
    // still count) — the per-user task collection is small.
    final now = DateTime.now();
    final missed = <String>[];
    var active = 0;
    for (final task in tasks) {
      if (ScoreEngine.isMissed(task, now: now)) {
        missed.add(task.id!);
      } else if (task.status == TaskStatus.active) {
        active++;
      }
    }
    if (missed.isNotEmpty) await _users.markMissed(email, missed);
    return active == 0;
  }

  /// Whether the health profile is finished, according to [answers].
  bool get profileCreated => answers['healthProfileCreated'] == true;

  /// Done once the server has answered. Anything that works out new totals from
  /// the old ones waits for this: the phone's copy may be behind another phone,
  /// and saving from it would undo what happened there.
  // ponytail: offline, Firestore answers from the phone's copy after about 10 s
  // and saves go ahead from that. Two phones on one account can then lose
  // streak days; working the streak out from the history would fix it.
  Future<void> get fresh => _fresh;
  Future<void> _fresh = Future.value();

  /// Whose record this holds. Until the signed-in user's own is in, nothing
  /// here may be shown or saved as theirs.
  Object? _owner;

  /// Shows the copy saved on this phone at once, then the server's.
  Future<void> init() async {
    final fresh = Completer<void>();
    _fresh = fresh.future;
    emit(UserLoading());
    final email = _email;
    // This cubit outlives a sign-out. If the read below fails, the next user
    // must not be left with the previous one's data.
    if (_owner != email) _clear();
    try {
      final saved = await _users.cached(email);
      if (saved != null) {
        _read(saved);
        emit(_loadedState());
      }
      final stored = await _users.load(email);
      // Someone else signed in meanwhile.
      if (_auth.email != email) return;
      if (stored != null) {
        _read(stored);
        _migrate(email);
      } else {
        await _create();
      }
      emit(_loadedState());
    } finally {
      fresh.complete();
    }
    _recordScore();
  }

  /// Gives users from before the current fields their starting values. Nothing
  /// to write once they have them.
  void _migrate(String email) {
    final patch = UserRecord.migrationPatch(answers);
    if (patch.isEmpty) return;
    // Not awaited: offline it only finishes after reconnecting.
    _users
        .merge(email, patch)
        .catchError((Object e) => logger.e('Migration failed: $e'));
  }

  /// Keeps today's score for the progress chart, if it is new. Nothing waits
  /// for it: a missed day is only a gap in the chart.
  Future<void> _recordScore() async {
    final total = health?.total;
    final day = ScoreEngine.localDateString(DateTime.now());
    final scores = answers[Track.scoresField] as Map? ?? {};
    if (total == null || scores[day] == total) return;
    answers = {
      ...answers,
      Track.scoresField: {...scores, day: total},
    };
    try {
      await _users.updateEntry(_email, Track.scoresField, day, total);
    } catch (e) {
      logger.e('Recording the score failed: $e');
    }
  }

  void _clear() {
    answers = {};
    prizeMoney = xp = 0;
    currentStreak = longestStreak = lostStreak = 0;
    lastActiveDate = null;
    _lastCompletion = null;
    _owner = null;
  }

  Future<void> _create() async {
    _clear();
    final email = _email;
    _owner = email;
    final record = UserRecord(
      email: email,
      healthScore: 0,
      streak: 0,
      prizeMoney: 0,
      name: _auth.name,
      totalTask: 0,
      healthProfileCreated: false,
    );
    await _users.create(email, record.toMap());
  }

  void _read(Map<String, dynamic> map) {
    // Normalize via the schema: clamps healthScore to 0-100, floors
    // coins/xp/streaks at 0, and derives the new gamification fields from the
    // legacy values for pre-migration docs.
    final s = UserRecord.fromMap(map);
    _owner = _auth.email;
    answers = map;
    prizeMoney = s.prizeMoney;
    xp = s.xp;
    // A check-in is stored before its streak, so closing the app in between
    // leaves days that still have to count. Only the user's own check-ins have
    // a mood.
    var stored = s.currentStreak;
    var active = s.lastActiveDate;
    final days = CheckIns.from(map).byDay;
    for (final day in days.keys.toList()..sort()) {
      if (days[day]!.mood == null || active == null) continue;
      if (day.compareTo(active) <= 0) continue;
      stored = ScoreEngine.updateStreak(
          current: stored, lastActiveDate: active, now: DateTime.parse(day));
      active = day;
    }
    // A streak that lapsed while the app was closed ends now, not at the next
    // completed task.
    currentStreak = ScoreEngine.streakAfterGap(
        current: stored, lastActiveDate: active, now: DateTime.now());
    lostStreak = ScoreEngine.savableStreak(
        stored: stored, lastActiveDate: active, now: DateTime.now());
    longestStreak = max(s.longestStreak, stored);
    lastActiveDate = active;
  }

  /// Saves the finished questionnaire.
  Future<void> saveProfile(Map<String, dynamic> answers) async {
    await _users.merge(_email, {
      ...answers,
      // For older versions of the app. This one works it out from the answers
      // every time.
      'assessmentScore': HealthScore.from(answers)?.total ?? 0,
      'healthProfileCreated': true,
    });
    await _auth.setProfileReady(true);
  }

  /// Saves the user's own test results. Replaces the earlier ones, so a result
  /// they cleared is gone.
  Future<void> saveReadings(Map<String, dynamic> readings) async {
    await _users.update(_email, {HeartScore.field: readings});
    answers = {...answers, HeartScore.field: readings};
  }

  /// Spends coins to pick a lost streak up where it ended.
  Future<void> saveStreak() async {
    await _fresh;
    if (lostStreak == 0 || prizeMoney < ScoreEngine.streakCost) return;
    final lost = lostStreak;
    lostStreak = 0; // A second tap must not pay twice.
    // Anything done today already started a new streak of 1.
    final days = lost + currentStreak;
    final now = DateTime.now();
    final active = currentStreak > 0
        ? lastActiveDate!
        : ScoreEngine.localDateString(
            DateTime(now.year, now.month, now.day - 1));
    // Counts at once: offline, the write only finishes after reconnecting, and
    // a check-in before that must build on the saved streak.
    final before = _days;
    prizeMoney -= ScoreEngine.streakCost;
    _days =
        (current: days, longest: max(longestStreak, days), lastActive: active);
    // An Undo from before this would bring back the old totals.
    _lastCompletion = null;
    emit(_loadedState());
    try {
      await _users.saveStreak(_email, _days, cost: ScoreEngine.streakCost);
    } catch (e) {
      logger.e('saveStreak failed: $e');
      lostStreak = lost;
      prizeMoney += ScoreEngine.streakCost;
      _days = before;
      emit(_loadedState());
    }
  }

  /// Adds what the phone's health app knows about the days before today.
  Future<void> fillCheckIns(Map<String, CheckIn> measured) async {
    await _fresh;
    final missing = CheckIns.from(answers).missing(measured, DateTime.now());
    if (missing.isEmpty) return;
    final saved = {
      for (final MapEntry(:key, :value) in missing.entries)
        key: CheckIns.toMap(value)
    };
    await _users.merge(_email, {CheckIns.field: saved});
    answers = {
      ...answers,
      CheckIns.field: {...?answers[CheckIns.field] as Map?, ...saved},
    };
    emit(_loadedState());
    _recordScore();
  }

  /// Stores today's check-in, replacing an earlier one from today. It counts
  /// towards the streak like a task does. Shows it first: offline, Firestore
  /// only finishes the write once it reconnects.
  Future<void> saveCheckIn(CheckIn checkIn) async {
    final now = DateTime.now();
    final day = ScoreEngine.localDateString(now);
    final email = _email;
    final saved = CheckIns.toMap(checkIn);
    final previous = (answers[CheckIns.field] as Map?)?[day];
    void show(Object? entry) {
      final all = {...?answers[CheckIns.field] as Map?, day: entry};
      if (entry == null) all.remove(day);
      answers = {...answers, CheckIns.field: all};
      emit(_loadedState());
    }

    show(saved);
    // The answers don't build on older totals, so they are stored right away.
    // Only the streak has to wait for the server's copy.
    final stored = _users.updateEntry(email, CheckIns.field, day, saved)
      ..ignore();
    await _fresh;
    final before = _days;
    final current = ScoreEngine.updateStreak(
        current: currentStreak, lastActiveDate: lastActiveDate, now: now);
    _days = (
      current: current,
      longest: max(longestStreak, current),
      lastActive: day
    );
    // An Undo from before this would bring back the old streak.
    _lastCompletion = null;
    show(saved);
    try {
      await Future.wait([stored, _users.saveStreak(email, _days)]);
    } catch (e) {
      logger.e('saveCheckIn failed: $e');
      _days = before;
      show(previous);
      rethrow;
    }
    _recordScore();
  }

  /// Adds a task for the signed-in user. [dueAt] defaults to [hours] from now.
  Future<void> addTask(String name, double hours, {int? dueAt}) async {
    if (name.isEmpty) {
      logger.e('Task Name is Empty');
      return;
    }
    emit(UserLoading());
    final email = _email;
    // Auto-id docs (not the name as id): no '/'-in-doc-id problem, duplicate
    // names are fine, and completion history is kept.
    final record = TaskRecord.create(
      taskName: name,
      taskTotalTime: hours,
      now: DateTime.now().millisecondsSinceEpoch,
      dueAt: dueAt,
    );
    try {
      await _users.addTask(
          email, {...record.toMap(), 'email': email, 'name': _auth.name});
    } catch (e) {
      // The batch is atomic, so nothing was written or counted.
      logger.e('addTask failed: $e');
    }
    // Leaves the spinner either way.
    if (_owner == email) emit(_loadedState());
  }

  /// Complete a task: mark it `completed` (NEVER delete — completion history is
  /// kept), award xp + coins and advance the day-based streak via
  /// [ScoreEngine]. [docId] is the Firestore id, which resolves both new auto-id
  /// docs and legacy taskName-id docs.
  Future<void> completeTask(String docId) async {
    // Re-entrancy guard: a rapid double-tap must not double-award. The read and
    // the commit are separate round-trips, so the status check alone can't catch
    // a duplicate still in flight.
    if (!_completing.add(docId)) return;
    try {
      await _fresh;
      // Null when they signed out while this waited.
      final email = _auth.email;
      if (email == null || _owner != email) return;
      final task = await _users.task(email, docId);
      // Only an active task can be completed, so a stale doc never awards twice.
      if (task == null || task.status != TaskStatus.active) return;
      await _award(email, docId, task);
    } finally {
      _completing.remove(docId);
    }
  }

  Future<void> _award(String email, String docId, TaskRecord task) async {
    // What an Undo restores.
    final before = (xp: xp, coins: prizeMoney, days: _days);
    emit(UserLoading());

    final now = DateTime.now();
    final outcome = ScoreEngine.completion(
      now: now,
      dueAtMs: task.dueAt,
      currentXp: xp,
      currentStreak: currentStreak,
      longestStreak: longestStreak,
      lastActiveDate: lastActiveDate,
    );
    final days = (
      current: outcome.newStreak,
      longest: outcome.newLongestStreak,
      lastActive: outcome.lastActiveDate
    );

    try {
      await _users.completeTask(
        email,
        docId,
        completedAt: now.millisecondsSinceEpoch,
        onTime: outcome.onTime,
        dueAt: task.dueAt,
        xpAward: outcome.xpAward,
        coinsAward: outcome.coinsAward,
        streak: days,
      );
    } catch (e) {
      logger.e('completeTask failed: $e');
      // Nothing was written, so the totals are unchanged. Leave the spinner.
      emit(_loadedState());
      return;
    }

    xp = outcome.newXp;
    prizeMoney += outcome.coinsAward;
    _days = days;
    _lastCompletion = (
      docId: docId,
      xpAward: outcome.xpAward,
      coinsAward: outcome.coinsAward,
      xp: before.xp,
      coins: before.coins,
      days: before.days,
    );

    emit(_loadedState(
      justCompleted: true,
      leveledUpTo: outcome.leveledUp ? outcome.newLevel : null,
    ));
  }

  /// Reverse the most recent completion (the Undo snackbar action): flip the
  /// task back to active and restore the exact pre-completion user totals. A
  /// no-op once the snapshot is consumed or another completion has replaced it.
  Future<void> undoCompleteTask() async {
    final last = _lastCompletion;
    if (last == null) return;
    _lastCompletion = null;

    emit(UserLoading());
    try {
      await _users.undoCompletion(
        _email,
        last.docId,
        xpAward: last.xpAward,
        coinsAward: last.coinsAward,
        streak: last.days,
      );
    } catch (e) {
      logger.e('undoCompleteTask failed: $e');
      emit(_loadedState());
      return;
    }

    xp = last.xp;
    prizeMoney = last.coins;
    _days = last.days;
    emit(_loadedState());
  }

  /// The current in-memory snapshot as a Loaded state. Centralizes the emit so
  /// the success and error paths can't drift. [justCompleted]/[leveledUpTo] are
  /// transient signals for the home-screen listeners (Undo / level-up).
  UserLoaded _loadedState({
    bool justCompleted = false,
    int? leveledUpTo,
  }) =>
      UserLoaded(
        health: health,
        checkIns: CheckIns.from(answers),
        streak: currentStreak,
        longestStreak: longestStreak,
        lostStreak: prizeMoney >= ScoreEngine.streakCost ? lostStreak : 0,
        prizeMoney: prizeMoney,
        xp: xp,
        justCompleted: justCompleted,
        leveledUpTo: leveledUpTo,
      );
}

/// The awards of the last completion and the totals from before it, so it can
/// be reversed by [UserCubit.undoCompleteTask].
typedef _LastCompletion = ({
  String docId,
  int xpAward,
  int coinsAward,
  int xp,
  int coins,
  Streak days,
});
