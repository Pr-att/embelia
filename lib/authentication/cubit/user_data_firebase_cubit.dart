import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:meta/meta.dart';

import '../../utils/check_ins.dart';
import '../../utils/constants.dart';
import '../../utils/health_score.dart';
import '../../utils/heart_score.dart';
import '../../utils/progress.dart';
import '../../utils/score_engine.dart';
import '../user_auth.dart';
import '../user_data_schema.dart';

part 'user_data_firebase_state.dart';

class UserDataFirebaseCubit extends Cubit<UserDataFirebaseState> {
  UserDataFirebaseCubit() : super(UserDataFirebaseInitial());

  final data = FirebaseFirestore.instance.collection('users');

  /// The user's stored record, including their questionnaire answers.
  Map<String, dynamic> answers = {};

  /// Always worked out from [answers], so it can't drift from them.
  HealthScore? get health => HealthScore.from(answers);

  int totalTask = 0;
  int streak = 0;
  int prizeMoney = 0;
  int xp = 0;
  int currentStreak = 0;
  int longestStreak = 0;
  int lostStreak = 0;
  String? lastActiveDate;
  _LastCompletion? _lastCompletion;

  /// Task doc ids with a completion in flight — blocks a double-tap from
  /// double-awarding before the first commit lands (the status guard only
  /// closes the window once the write is visible).
  final Set<String> _completing = {};
  String taskName = '';
  bool isTaskComplete = false;
  dynamic time;
  dynamic currentTime;

  setTaskName(String value) {
    taskName = value;
    emit(UserDataFirebaseInitial());
  }

  setTaskComplete(bool value) {
    isTaskComplete = value;
    emit(UserDataFirebaseInitial());
  }

  setTime(dynamic value) {
    time = value;
    emit(UserDataFirebaseInitial());
  }

  setCurrentTime(dynamic value) {
    currentTime = value;
    emit(UserDataFirebaseInitial());
  }

  Future<bool> doesUserExist() async {
    DocumentSnapshot snapshot = await data.doc(UserAuth().userEmail).get();
    return snapshot.exists;
  }

  /// Whether the health profile is finished. Creates the record of a brand-new
  /// user on the way. One read, because the opening screen waits for it.
  Future<bool> doesUserHealthProfileExist() async {
    final snapshot = await data.doc(UserAuth().userEmail).get();
    if (!snapshot.exists) await createUserData();
    answers = snapshot.data() ?? {};
    final ready = snapshot.data()?['healthProfileCreated'] == true;
    await UserAuth.setProfileReady(ready);
    return ready;
  }

  /// Files unfinished tasks from earlier days as missed, then says whether the
  /// user needs fresh Gemini tasks: they have a health profile and nothing
  /// active. Without the filing, one ignored task would block new ones forever.
  Future<bool> shouldGenerateRecommendedTasks() async {
    final snapshot = await data.doc(UserAuth().userEmail).get();
    if (!snapshot.exists) return false;
    if (snapshot.data()?['healthProfileCreated'] != true) return false;
    // Completed tasks are now retained as history, so "no tasks" means no
    // ACTIVE tasks. Count client-side (a missing status reads as active, so
    // legacy docs still count) — the per-user task collection is small.
    final tasks =
        await data.doc(UserAuth().userEmail).collection('totalTask').get();
    final now = DateTime.now();
    final batch = FirebaseFirestore.instance.batch();
    var active = 0;
    var missed = 0;
    for (final d in tasks.docs) {
      final task = TaskRecord.fromMap(d.data());
      if (ScoreEngine.isMissed(task, now: now)) {
        // ponytail: one batch holds 500 writes; split it if anyone gets there.
        batch.update(d.reference, {'status': TaskStatus.missed.value});
        missed++;
      } else if (task.status == TaskStatus.active) {
        active++;
      }
    }
    if (missed > 0) await batch.commit();
    return active == 0;
  }

  Future init() async {
    emit(UserDataFirebaseLoading());
    if (await doesUserExist()) {
      await getUserData();
    } else {
      await createUserData();
    }
    emit(_loadedState());
    _recordScore();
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
      await data.doc(UserAuth().userEmail).update({
        FieldPath([Track.scoresField, day]): total,
      });
    } catch (e) {
      logger.e('Recording the score failed: $e');
    }
  }

  Future createUserData() async {
    // This cubit outlives a sign-out, so drop the previous user's totals.
    answers = {};
    totalTask = streak = prizeMoney = xp = 0;
    currentStreak = longestStreak = lostStreak = 0;
    lastActiveDate = null;
    final userData = UserDataSchema(
      email: UserAuth().userEmail,
      healthScore: 0,
      streak: 0,
      prizeMoney: 0,
      name: UserAuth().userName,
      totalTask: 0,
      healthProfileCreated: false,
    );

    final json = userData.toMap();
    await data.doc(UserAuth().userEmail).set(json);
  }

  Future getUserData() async {
    final snapshot = await data.doc(UserAuth().userEmail).get();
    if (!snapshot.exists) return;
    final map = snapshot.data();
    // Normalize via the schema: clamps healthScore to 0-100, floors
    // coins/xp/streaks at 0, and derives the new gamification fields from the
    // legacy values for pre-migration docs.
    final s = UserDataSchema.fromMap(map ?? const <String, dynamic>{});
    answers = map ?? {};
    totalTask = s.totalTask;
    prizeMoney = s.prizeMoney;
    xp = s.xp;
    // A streak that lapsed while the app was closed ends now, not at the next
    // completed task.
    currentStreak = ScoreEngine.streakAfterGap(
        current: s.currentStreak,
        lastActiveDate: s.lastActiveDate,
        now: DateTime.now());
    lostStreak = ScoreEngine.savableStreak(
        stored: s.currentStreak,
        lastActiveDate: s.lastActiveDate,
        now: DateTime.now());
    longestStreak = s.longestStreak;
    lastActiveDate = s.lastActiveDate;
    // The displayed streak is now the day-based currentStreak.
    streak = currentStreak;

    // Lazy, non-destructive migration: users created before the gamification
    // fields existed get them initialized (derived from their legacy values) on
    // first read. Gated on `assessmentScore`, so once written this is a no-op —
    // steady-state reads never write.
    final patch =
        UserDataSchema.migrationPatch(map ?? const <String, dynamic>{});
    if (patch.isNotEmpty) {
      await data.doc(UserAuth().userEmail).set(patch, SetOptions(merge: true));
    }
  }

  /// Saves the user's own test results. Replaces the earlier ones, so a result
  /// they cleared is gone.
  Future<void> saveReadings(Map<String, dynamic> readings) async {
    await data.doc(UserAuth().userEmail).update({HeartScore.field: readings});
    answers = {...answers, HeartScore.field: readings};
  }

  /// Spends coins to pick a lost streak up where it ended.
  Future<void> saveStreak() async {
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
    try {
      await data.doc(UserAuth().userEmail).update({
        'prizeMoney': FieldValue.increment(-ScoreEngine.streakCost),
        'currentStreak': days,
        'longestStreak': max(longestStreak, days),
        'lastActiveDate': active,
      });
    } catch (e) {
      logger.e('saveStreak failed: $e');
      lostStreak = lost;
      emit(_loadedState());
      return;
    }
    prizeMoney -= ScoreEngine.streakCost;
    streak = currentStreak = days;
    longestStreak = max(longestStreak, days);
    lastActiveDate = active;
    // An Undo from before this would bring back the old totals.
    _lastCompletion = null;
    emit(_loadedState());
  }

  /// Adds what Apple Health knows about the days before today.
  Future<void> fillCheckIns(Map<String, CheckIn> measured) async {
    final missing = CheckIns.from(answers).missing(measured, DateTime.now());
    if (missing.isEmpty) return;
    final saved = {
      for (final MapEntry(:key, :value) in missing.entries)
        key: CheckIns.toMap(value)
    };
    await data
        .doc(UserAuth().userEmail)
        .set({CheckIns.field: saved}, SetOptions(merge: true));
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
    final before = (answers, currentStreak, longestStreak, lastActiveDate);
    final now = DateTime.now();
    final day = ScoreEngine.localDateString(now);
    final saved = CheckIns.toMap(checkIn);
    streak = currentStreak = ScoreEngine.updateStreak(
        current: currentStreak, lastActiveDate: lastActiveDate, now: now);
    longestStreak = max(longestStreak, currentStreak);
    lastActiveDate = day;
    // An Undo from before this would bring back the old streak.
    _lastCompletion = null;
    answers = {
      ...answers,
      CheckIns.field: {...?answers[CheckIns.field] as Map?, day: saved},
    };
    emit(_loadedState());
    try {
      await data.doc(UserAuth().userEmail).update({
        FieldPath([CheckIns.field, day]): saved,
        FieldPath(const ['currentStreak']): currentStreak,
        FieldPath(const ['longestStreak']): longestStreak,
        FieldPath(const ['lastActiveDate']): lastActiveDate,
      });
    } catch (e) {
      logger.e('saveCheckIn failed: $e');
      answers = before.$1;
      streak = currentStreak = before.$2;
      longestStreak = before.$3;
      lastActiveDate = before.$4;
      emit(_loadedState());
      rethrow;
    }
    _recordScore();
  }

  Future addUserTaskData(Map<String, dynamic> taskData, {int? dueAt}) async {
    if (taskName.isEmpty) {
      logger.e('Task Name is Empty');
      return;
    }
    emit(UserDataFirebaseLoading());
    final email = taskData['email'];
    final totalTime = (taskData['taskTotalTime'] as num?)?.toDouble() ?? 0.0;
    // Auto-id docs (no longer taskName-as-id): kills the '/'-in-doc-id problem,
    // allows duplicate names, and enables completion history. The shared
    // TaskRecord writes createdAt/dueAt/status; legacy taskStartTime is kept so
    // the current list UI renders unchanged. [dueAt] is the user's chosen due
    // date (defaults to now + taskTotalTime hours when not picked).
    final record = TaskRecord.create(
      taskName: taskName,
      taskTotalTime: totalTime,
      now: DateTime.now().millisecondsSinceEpoch,
      dueAt: dueAt,
    );
    try {
      // One atomic batch: create the task doc (auto id) and bump the counter
      // together. FieldValue.increment removes the old read-modify-write race
      // on totalTask.
      final batch = FirebaseFirestore.instance.batch();
      final taskDoc = data.doc(email).collection('totalTask').doc();
      batch.set(taskDoc, {
        ...record.toMap(),
        'email': email,
        'name': taskData['name'],
      });
      batch.update(data.doc(email), {'totalTask': FieldValue.increment(1)});
      await batch.commit();
      totalTask += 1;
      emit(_loadedState());
    } catch (e) {
      logger.e('addUserTaskData failed: $e');
      // The batch is atomic, so on failure nothing was written and totalTask
      // was not bumped locally. Re-emit Loaded so the UI leaves the spinner.
      emit(_loadedState());
    }
  }

  /// Complete a task: mark it `completed` (NEVER delete — completion history is
  /// kept) and award xp + coins and advance the day-based streak via
  /// [ScoreEngine]. The home list passes the real Firestore [docId], which
  /// resolves both new auto-id docs and legacy taskName-id docs.
  Future completeTask(String docId) async {
    // Re-entrancy guard: a rapid double-tap must not double-award. The get()
    // and the batch commit are separate round-trips, so the status check alone
    // can't catch a duplicate still in flight.
    if (_completing.contains(docId)) return;
    _completing.add(docId);
    try {
      final email = UserAuth().userEmail;
      final taskDoc = data.doc(email).collection('totalTask').doc(docId);
      final snapshot = await taskDoc.get();
      if (!snapshot.exists) return;
      final record = TaskRecord.fromMap(snapshot.data() ?? const {}, id: docId);
      // Idempotency: only an active task can be completed. The list only shows
      // active tasks, but guard against a double-tap or a stale doc so awards
      // are never granted twice.
      if (record.status != TaskStatus.active) return;

      // Snapshot the pre-completion values so an Undo can restore them exactly.
      final prevXp = xp;
      final prevCoins = prizeMoney;
      final prevCurrentStreak = currentStreak;
      final prevLongestStreak = longestStreak;
      final prevLastActiveDate = lastActiveDate;

      emit(UserDataFirebaseLoading());

      final now = DateTime.now();
      final outcome = ScoreEngine.completion(
        now: now,
        dueAtMs: record.dueAt,
        currentXp: xp,
        currentStreak: currentStreak,
        longestStreak: longestStreak,
        lastActiveDate: lastActiveDate,
      );

      try {
        // One atomic batch: the status flip and the xp/coins/streak award commit
        // together, so a partial failure can never mark a task completed without
        // awarding it (which the idempotency guard would then block from retry).
        // Coins/xp only grow → FieldValue.increment avoids the read-modify-write
        // counter race; streak values are computed, so written directly.
        // dueAt is persisted so a legacy doc that never stored one is correct for
        // history.
        final batch = FirebaseFirestore.instance.batch();
        batch.update(taskDoc, {
          'status': TaskStatus.completed.value,
          'completedAt': now.millisecondsSinceEpoch,
          'onTime': outcome.onTime,
          'dueAt': record.dueAt,
        });
        batch.update(data.doc(email), {
          'xp': FieldValue.increment(outcome.xpAward),
          'prizeMoney': FieldValue.increment(outcome.coinsAward),
          'currentStreak': outcome.newStreak,
          'longestStreak': outcome.newLongestStreak,
          'lastActiveDate': outcome.lastActiveDate,
        });
        await batch.commit();
      } catch (e) {
        logger.e('completeTask failed: $e');
        // The batch is atomic, so on failure nothing was written and the
        // in-memory state is still pre-completion. Re-emit Loaded so the UI
        // leaves the spinner instead of hanging on it.
        emit(_loadedState());
        return;
      }

      // Commit succeeded → sync the in-memory state for the emit.
      xp = outcome.newXp;
      prizeMoney += outcome.coinsAward;
      currentStreak = outcome.newStreak;
      longestStreak = outcome.newLongestStreak;
      lastActiveDate = outcome.lastActiveDate;
      streak = outcome.newStreak;

      // Remember this completion so the Undo snackbar can reverse it exactly.
      _lastCompletion = _LastCompletion(
        docId: docId,
        xpAward: outcome.xpAward,
        coinsAward: outcome.coinsAward,
        prevXp: prevXp,
        prevCoins: prevCoins,
        prevCurrentStreak: prevCurrentStreak,
        prevLongestStreak: prevLongestStreak,
        prevLastActiveDate: prevLastActiveDate,
      );

      emit(_loadedState(
        justCompleted: true,
        leveledUpTo: outcome.leveledUp ? outcome.newLevel : null,
      ));
    } finally {
      _completing.remove(docId);
    }
  }

  /// Reverse the most recent completion (the Undo snackbar action): flip the
  /// task back to active and restore the exact pre-completion user totals. A
  /// no-op once the snapshot is consumed or another completion has replaced it.
  Future undoCompleteTask() async {
    final last = _lastCompletion;
    if (last == null) return;
    _lastCompletion = null;

    final email = UserAuth().userEmail;
    final taskDoc = data.doc(email).collection('totalTask').doc(last.docId);
    emit(UserDataFirebaseLoading());
    try {
      final batch = FirebaseFirestore.instance.batch();
      batch.update(taskDoc, {
        'status': TaskStatus.active.value,
        'completedAt': FieldValue.delete(),
        'onTime': FieldValue.delete(),
      });
      // Decrement the counters back and restore the exact prior streak state.
      batch.update(data.doc(email), {
        'xp': FieldValue.increment(-last.xpAward),
        'prizeMoney': FieldValue.increment(-last.coinsAward),
        'currentStreak': last.prevCurrentStreak,
        'longestStreak': last.prevLongestStreak,
        'lastActiveDate': last.prevLastActiveDate,
      });
      await batch.commit();
    } catch (e) {
      logger.e('undoCompleteTask failed: $e');
      emit(_loadedState());
      return;
    }

    xp = last.prevXp;
    prizeMoney = last.prevCoins;
    currentStreak = last.prevCurrentStreak;
    longestStreak = last.prevLongestStreak;
    lastActiveDate = last.prevLastActiveDate;
    streak = last.prevCurrentStreak;

    emit(_loadedState());
  }

  /// The current in-memory snapshot as a Loaded state. Centralizes the emit so
  /// the success and error paths can't drift. [justCompleted]/[leveledUpTo] are
  /// transient signals for the home-screen listeners (Undo / level-up).
  UserDataFirebaseLoaded _loadedState({
    bool justCompleted = false,
    int? leveledUpTo,
  }) =>
      UserDataFirebaseLoaded(
        health: health,
        checkIns: CheckIns.from(answers),
        totalTask: totalTask,
        streak: streak,
        longestStreak: longestStreak,
        lostStreak: prizeMoney >= ScoreEngine.streakCost ? lostStreak : 0,
        prizeMoney: prizeMoney,
        xp: xp,
        taskName: taskName,
        isTaskComplete: isTaskComplete,
        time: time,
        currentTime: currentTime,
        justCompleted: justCompleted,
        leveledUpTo: leveledUpTo,
      );
}

/// A snapshot of the pre-completion user totals + the awards granted, kept so
/// the last completion can be reversed by [UserDataFirebaseCubit.undoCompleteTask].
class _LastCompletion {
  final String docId;
  final int xpAward;
  final int coinsAward;
  final int prevXp;
  final int prevCoins;
  final int prevCurrentStreak;
  final int prevLongestStreak;
  final String? prevLastActiveDate;

  const _LastCompletion({
    required this.docId,
    required this.xpAward,
    required this.coinsAward,
    required this.prevXp,
    required this.prevCoins,
    required this.prevCurrentStreak,
    required this.prevLongestStreak,
    required this.prevLastActiveDate,
  });
}
