import 'dart:async';

import 'package:embelia/core/local_storage.dart';
import 'package:embelia/features/account/auth_service.dart';
import 'package:embelia/features/assistant/open_ai.dart';
import 'package:embelia/features/cases/cases.dart';
import 'package:embelia/features/health/check_ins.dart';
import 'package:embelia/features/health/streak.dart';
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

  Future<void> _write(Map<String, dynamic> fields) {
    writes.add(fields);
    return acknowledged();
  }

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
  Future<void> updateEntry(String email, List<String> path, Object? value) =>
      _write({path.join('.'): value});
  @override
  Future<void> saveStreak(String email, Streak streak) => _write({
        'currentStreak': streak.current,
        'longestStreak': streak.longest,
        'lastActiveDate': streak.lastActive,
      });
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

String daysAgo(int days) {
  final now = DateTime.now();
  return dayKey(DateTime(now.year, now.month, now.day - days));
}

Map<String, dynamic> record({int streak = 0, int active = 1}) => {
      'healthProfileCreated': true,
      'currentStreak': streak,
      'longestStreak': streak,
      'lastActiveDate': daysAgo(active),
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
    expect((cubit.currentStreak, cubit.longestStreak), (12, 12));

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
    users.server.complete(record(streak: 9));
    await cubit.init();
    auth.email = 'b@example.com';
    users.server = Completer()..future.ignore();
    users.server.completeError(StateError('unavailable'));
    await expectLater(cubit.init(), throwsStateError);
    expect(cubit.state, isA<UserFailed>());
    expect(cubit.answers, isEmpty);
    expect(cubit.currentStreak, 0);
  });

  test('a case keeps its clues until it is started over', () async {
    users.server.complete({
      ...record(),
      'checkIns': {
        for (var i = 1; i <= 21; i++) daysAgo(i): {'sleep': 7, 'mood': 3},
      },
      'cases': {
        'coffee': {for (var i = 1; i <= 20; i++) daysAgo(i): i.isEven},
      },
    });
    await cubit.init();
    users.writes.clear();
    Cases cases() => (cubit.state as UserLoaded).cases;
    expect(cases().open, isNull);
    await cubit.addClue(true); // No case is open.
    expect(users.writes, isEmpty);

    await cubit.openCase(Mystery.coffee);
    expect(cases().open!.clues, hasLength(20));
    await cubit.saveCheckIn(checkIn);
    await cubit.addClue(true);
    expect(users.writes.last, {'cases.coffee.${daysAgo(0)}': true});
    expect(cases().open!.verdict(CheckIns.from(cubit.answers)), isNotNull);

    // Putting it away and looking at it again loses nothing.
    await cubit.openCase(null);
    await cubit.openCase(Mystery.coffee);
    expect(cases().open!.clues, hasLength(21));
    await cubit.restartCase();
    expect(users.writes.last, {'cases.coffee': {}});
    expect(cases().open!.clues, isEmpty);
    await cubit.openCase(null);
    expect(cases().open, isNull);
  });

  test('a refused clue is taken back', () async {
    users.server.complete({...record(), 'openCase': 'talk'});
    await cubit.init();
    users.acknowledged = () async => throw StateError('refused');
    await cubit.addClue(true);
    expect((cubit.state as UserLoaded).cases.open!.clues, isEmpty);
  });
}
