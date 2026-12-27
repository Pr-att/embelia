import 'dart:async';

import 'package:embelia/core/local_storage.dart';
import 'package:embelia/features/account/auth_service.dart';
import 'package:embelia/features/assistant/open_ai.dart';
import 'package:embelia/features/health/check_ins.dart';
import 'package:embelia/features/tasks/score_engine.dart';
import 'package:embelia/features/user/user_cubit.dart';
import 'package:embelia/features/user/user_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeAuth implements AuthService {
  @override
  String? email = 'a@example.com';
  @override
  String get name => 'A';
  @override
  Future<void> setProfileReady(bool ready) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeUsers implements UserRepository {
  /// What the phone has saved, by email.
  final saved = <String, Map<String, dynamic>>{};

  /// The server's answer, which the test gives when it likes.
  Completer<Map<String, dynamic>?> server = Completer();

  /// Every write, and when it is acknowledged.
  final writes = <Map<String, dynamic>>[];
  Future<void> Function() acknowledged = () async {};

  final taskDocs = <String, TaskRecord>{};

  Future<void> _write(Map<String, dynamic> fields) {
    writes.add(fields);
    return acknowledged();
  }

  Map<String, dynamic> _streak(Streak s) => {
        'currentStreak': s.current,
        'longestStreak': s.longest,
        'lastActiveDate': s.lastActive,
      };

  @override
  Future<Map<String, dynamic>?> cached(String email) async => saved[email];
  @override
  Future<Map<String, dynamic>?> load(String email) => server.future;
  @override
  Future<void> create(String email, Map<String, dynamic> record) =>
      _write(record);
  @override
  Future<void> merge(String email, Map<String, dynamic> fields) =>
      _write(fields);
  @override
  Future<void> update(String email, Map<String, dynamic> fields) =>
      _write(fields);
  @override
  Future<void> updateEntry(
          String email, String field, String key, Object? value) =>
      _write({'$field.$key': value});
  @override
  Future<void> saveStreak(String email, Streak streak, {int? cost}) =>
      _write({if (cost != null) 'cost': cost, ..._streak(streak)});
  @override
  Future<TaskRecord?> task(String email, String id) async => taskDocs[id];
  @override
  Future<void> completeTask(String email, String id,
          {required int completedAt,
          required bool onTime,
          required int dueAt,
          required int xpAward,
          required int coinsAward,
          required Streak streak}) =>
      _write(
          {'done': id, 'xp': xpAward, 'coins': coinsAward, ..._streak(streak)});
  @override
  Future<void> undoCompletion(String email, String id,
          {required int xpAward,
          required int coinsAward,
          required Streak streak}) =>
      _write({
        'undone': id,
        'xp': -xpAward,
        'coins': -coinsAward,
        ..._streak(streak)
      });
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

String daysAgo(int days) {
  final now = DateTime.now();
  return ScoreEngine.localDateString(
      DateTime(now.year, now.month, now.day - days));
}

Map<String, dynamic> record({int streak = 0, int active = 1, int coins = 0}) =>
    {
      'assessmentScore': 0,
      'healthProfileCreated': true,
      'currentStreak': streak,
      'longestStreak': streak,
      'lastActiveDate': daysAgo(active),
      'prizeMoney': coins,
    };

Future<void> tick() => Future<void>.delayed(Duration.zero);

void main() {
  const CheckIn checkIn = (sleep: 7.0, minutes: 30, mood: 3);
  final today = 'checkIns.${daysAgo(0)}';
  late FakeAuth auth;
  late FakeUsers users;
  late UserCubit cubit;

  setUp(() {
    auth = FakeAuth();
    users = FakeUsers();
    cubit = UserCubit(users, auth);
  });

  test('shows the saved copy first, then the server\'s', () async {
    users.saved['a@example.com'] = record(streak: 3);
    final load = cubit.init();
    await tick();
    expect((cubit.state as UserLoaded).streak, 3);

    users.server.complete(record(streak: 7));
    await load;
    expect((cubit.state as UserLoaded).streak, 7);
  });

  test('a check-in shows and is stored at once; its streak waits', () async {
    users.saved['a@example.com'] = record(streak: 3, active: 4);
    final load = cubit.init();
    await tick();
    final save = cubit.saveCheckIn(checkIn);
    await tick();
    expect(cubit.state, isA<UserLoaded>());
    expect((cubit.state as UserLoaded).checkIns.on(DateTime.now())?.mood, 3);
    expect(users.writes.single.keys, [today]);

    // Another phone kept the streak going.
    users.server.complete(record(streak: 7));
    await Future.wait([load, save]);
    expect(users.writes[1]['currentStreak'], 8);
    expect(users.writes[1]['longestStreak'], 8);
    expect((cubit.state as UserLoaded).checkIns.on(DateTime.now())?.mood, 3);
  });

  test('a refused check-in is taken back', () async {
    users.saved['a@example.com'] = record(streak: 3);
    users.server.complete(record(streak: 3));
    await cubit.init();
    users.acknowledged = () async => throw StateError('refused');
    await expectLater(cubit.saveCheckIn(checkIn), throwsStateError);
    final state = cubit.state as UserLoaded;
    expect(state.checkIns.on(DateTime.now()), isNull);
    expect(state.streak, 3);
  });

  test('offline, a check-in builds on the streak just paid for', () async {
    users.server.complete(record(streak: 10, active: 2, coins: 60));
    await cubit.init();
    users.acknowledged = () => Completer<void>().future;
    unawaited(cubit.saveStreak());
    unawaited(cubit.saveCheckIn(checkIn));
    await tick();
    expect(users.writes.last['currentStreak'], 11);
    expect(cubit.prizeMoney, 60 - ScoreEngine.streakCost);
  });

  test('an old record being upgraded offline does not block saving', () async {
    users.server.complete({'healthProfileCreated': true});
    users.acknowledged = () => Completer<void>().future;
    await cubit.init().timeout(const Duration(seconds: 1));
    await cubit.fresh.timeout(const Duration(seconds: 1));
  });

  test('sleep from the phone\'s health app never counts as typed in', () async {
    users.server.complete(record());
    await cubit.init();
    await cubit.saveCheckIn((sleep: 7, minutes: 40, mood: 4),
        typed: (sleep: 7, minutes: null, mood: null));
    await cubit
        .fillCheckIns({daysAgo(1): (sleep: 7.5, minutes: 40, mood: null)});
    expect(CheckIns.from(cubit.answers).byDay, hasLength(2));
    expect(CheckIns.typedIn(cubit.answers).byDay,
        {daysAgo(0): (sleep: 7.0, minutes: null, mood: 4)});
  });

  test('days that were checked in but never counted still count', () async {
    Map<String, dynamic> interrupted(int active, Map<int, int?> moods) => {
          ...record(streak: 10, active: active),
          'checkIns': {
            for (final MapEntry(:key, :value) in moods.entries)
              daysAgo(key): {'sleep': 7, if (value != null) 'mood': value},
          },
        };
    users.server.complete(interrupted(2, {1: 3, 0: 4}));
    await cubit.init();
    expect((cubit.currentStreak, cubit.longestStreak, cubit.lostStreak),
        (12, 12, 0));

    // Apple Health alone is not a check-in.
    users.server = Completer()..complete(interrupted(1, {0: null}));
    await cubit.init();
    expect(cubit.currentStreak, 10);
  });

  test('an answer meant for the previous user is dropped', () async {
    final load = cubit.init();
    await tick();
    auth.email = 'b@example.com';
    users.server.complete(record(streak: 9));
    await load;
    expect(cubit.answers, isEmpty);
    expect(cubit.currentStreak, 0);
  });

  test('an OpenAI key is only on for the person who added it', () async {
    SharedPreferences.setMockInitialValues({'openAiOwner': 'a@example.com'});
    final openAi = OpenAi(await LocalStorage.open(), auth);
    expect(openAi.isOn, true);
    auth.email = 'b@example.com';
    expect(openAi.isOn, false);
  });

  test('the next user never sees the previous one\'s data', () async {
    users.server.complete(record(streak: 9, coins: 200));
    await cubit.init();
    auth.email = 'b@example.com';
    users.server = Completer()..future.ignore();
    users.server.completeError(StateError('unavailable'));
    await expectLater(cubit.init(), throwsStateError);
    expect(cubit.answers, isEmpty);
    expect((cubit.currentStreak, cubit.prizeMoney), (0, 0));
  });

  group('completing a task', () {
    setUp(() async {
      users.taskDocs['walk'] = TaskRecord.create(
          taskName: 'Walk',
          taskTotalTime: 1,
          now: DateTime.now().millisecondsSinceEpoch);
      users.server.complete(record(streak: 3, coins: 5));
      await cubit.init();
    });

    (int, int, int, String?) totals() =>
        (cubit.xp, cubit.prizeMoney, cubit.currentStreak, cubit.lastActiveDate);

    test('awards xp, coins and a streak day', () async {
      await cubit.completeTask('walk');
      expect(totals(), (20, 15, 4, daysAgo(0)));
      expect(users.writes.single['done'], 'walk');
      expect((cubit.state as UserLoaded).justCompleted, true);
    });

    test('undo restores the totals, once', () async {
      await cubit.completeTask('walk');
      await cubit.undoCompleteTask();
      await cubit.undoCompleteTask();
      expect(totals(), (0, 5, 3, daysAgo(1)));
      expect(users.writes, hasLength(2));
      expect(users.writes.last, containsPair('lastActiveDate', daysAgo(1)));
      expect(users.writes.last, containsPair('coins', -10));
    });

    test('signing out while it waits awards nothing', () async {
      final auth = FakeAuth();
      final users = FakeUsers();
      users.taskDocs['t'] = TaskRecord.create(
          taskName: 'Walk',
          taskTotalTime: 1,
          now: DateTime.now().millisecondsSinceEpoch);
      final cubit = UserCubit(users, auth);
      unawaited(cubit.init());
      final done = cubit.completeTask('t');
      auth.email = null;
      users.server.complete({});
      await done;
      expect(users.writes.where((w) => w.containsKey('done')), isEmpty);
    });

    test('a double tap awards once', () async {
      await Future.wait(
          [cubit.completeTask('walk'), cubit.completeTask('walk')]);
      expect(users.writes, hasLength(1));
      expect(totals(), (20, 15, 4, daysAgo(0)));
    });
  });
}
