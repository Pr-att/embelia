import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:embelia/features/cases/cases.dart';
import 'package:embelia/features/health/check_ins.dart';
import 'package:embelia/core/logger.dart';
import 'package:embelia/features/health/health_score.dart';
import 'package:embelia/features/health/heart_score.dart';
import 'package:embelia/features/health/progress.dart';
import 'package:embelia/features/health/streak.dart';
import 'package:embelia/features/account/auth_service.dart';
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

  int currentStreak = 0;
  int longestStreak = 0;
  String? lastActiveDate;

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
      } else {
        await _create();
      }
      emit(_loadedState());
    } catch (_) {
      // With the phone's copy on screen there is nothing to say.
      if (_auth.email == email && state is UserLoading) emit(UserFailed());
      rethrow;
    } finally {
      fresh.complete();
    }
    _recordScore();
  }

  /// Keeps today's score for the progress chart, if it is new. Nothing waits
  /// for it: a missed day is only a gap in the chart.
  Future<void> _recordScore() async {
    final total = health?.total;
    final day = dayKey(DateTime.now());
    final scores = answers[Track.scoresField] as Map? ?? {};
    if (total == null || scores[day] == total) return;
    answers = {
      ...answers,
      Track.scoresField: {...scores, day: total},
    };
    try {
      await _users.updateEntry(_email, [Track.scoresField, day], total);
    } catch (e) {
      logger.e('Recording the score failed: $e');
    }
  }

  void _clear() {
    answers = {};
    currentStreak = longestStreak = 0;
    lastActiveDate = null;
    _owner = null;
  }

  Future<void> _create() async {
    _clear();
    final email = _email;
    _owner = email;
    await _users.create(email, {
      'email': email,
      'name': _auth.name,
      'currentStreak': 0,
      'longestStreak': 0,
      'healthProfileCreated': false,
    });
  }

  void _read(Map<String, dynamic> map) {
    _owner = _auth.email;
    answers = map;
    int days(String field) =>
        switch (map[field]) { final num n => n.toInt(), _ => 0 };
    final (stored, active) = CheckIns.from(map)
        .streak(days('currentStreak'), map['lastActiveDate'] as String?);
    // A streak that lapsed while the app was closed ends now, not at the next
    // check-in.
    currentStreak =
        StreakMath.stillAt(current: stored, last: active, now: DateTime.now());
    longestStreak = max(days('longestStreak'), stored);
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

  /// Stores today's check-in, replacing an earlier one from today, and counts it
  /// towards the streak. Shows it first: offline, Firestore only finishes the
  /// write once it reconnects. Of the sleep and activity, the
  /// assistant may only see what was [typed] in.
  Future<void> saveCheckIn(CheckIn checkIn, {CheckIn? typed}) async {
    final now = DateTime.now();
    final day = dayKey(now);
    final email = _email;
    final saved = {
      ...CheckIns.toMap(checkIn),
      if (typed != null) 'typed': CheckIns.toMap(typed),
    };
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
    final stored = _users.updateEntry(email, [CheckIns.field, day], saved)
      ..ignore();
    await _fresh;
    final before = _days;
    final current = StreakMath.after(
        current: currentStreak, last: lastActiveDate, now: now);
    _days = (
      current: current,
      longest: max(longestStreak, current),
      lastActive: day
    );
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

  /// Opens [mystery], or closes the open case when null. Its clues are kept.
  Future<void> openCase(Mystery? mystery) => _change(
      {Cases.openField: mystery?.name},
      (email) => _users.update(email, {Cases.openField: mystery?.name}));

  /// Clears the clues of the open case.
  Future<void> restartCase() async {
    final name = Cases.from(answers).open?.mystery.name;
    if (name == null) return;
    await _change({
      Cases.field: {...?answers[Cases.field] as Map?, name: {}}
    }, (email) => _users.updateEntry(email, [Cases.field, name], {}));
  }

  /// Stores today's clue in the open case.
  Future<void> addClue(bool yes) async {
    final file = Cases.from(answers).open;
    if (file == null) return;
    final name = file.mystery.name;
    final day = dayKey(DateTime.now());
    await _change({
      Cases.field: {
        ...?answers[Cases.field] as Map?,
        name: {...file.clues, day: yes},
      }
    }, (email) => _users.updateEntry(email, [Cases.field, name, day], yes));
  }

  /// Shows the changed [fields] at once, and takes them back if [save] fails.
  Future<void> _change(Map<String, dynamic> fields,
      Future<void> Function(String email) save) async {
    final before = {for (final key in fields.keys) key: answers[key]};
    final email = _email;
    void show(Map<String, dynamic> values) {
      answers = {...answers, ...values};
      emit(_loadedState());
    }

    show(fields);
    try {
      await save(email);
    } catch (e) {
      logger.e('Saving ${fields.keys} failed: $e');
      if (_owner == email) show(before);
    }
  }

  UserLoaded _loadedState() => UserLoaded(
        health: health,
        checkIns: CheckIns.from(answers),
        streak: currentStreak,
        longestStreak: longestStreak,
        cases: Cases.from(answers),
      );
}
