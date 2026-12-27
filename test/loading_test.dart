// ignore_for_file: depend_on_referenced_packages
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_firestore_platform_interface/cloud_firestore_platform_interface.dart';
import 'package:embelia/authentication/cubit/user_data_firebase_cubit.dart';
import 'package:embelia/geminiAI/open_ai.dart';
import 'package:embelia/localStorage/local_storage.dart';
import 'package:embelia/utils/check_ins.dart';
import 'package:embelia/utils/score_engine.dart';
import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the phone has saved, by email.
final saved = <String, Map<String, dynamic>>{};

/// The server's answer, which the test gives when it likes.
late Completer<Map<String, dynamic>?> server;

/// Every write, and when it is acknowledged.
final writes = <Map<String, dynamic>>[];
late Future<void> Function() acknowledged;

class _Store extends FirebaseFirestorePlatform {
  @override
  FirebaseFirestorePlatform delegateFor(
          {required FirebaseApp app, required String databaseId}) =>
      this;
  @override
  CollectionReferencePlatform collection(String path) =>
      _Collection(this, path);
  @override
  DocumentReferencePlatform doc(String path) => _Doc(this, path);
}

class _Collection extends CollectionReferencePlatform {
  _Collection(super.firestore, super.path);
  @override
  DocumentReferencePlatform doc([String? path]) =>
      _Doc(firestore, '${this.path}/$path');
}

class _Doc extends DocumentReferencePlatform {
  _Doc(super.firestore, super.path);

  @override
  Future<DocumentSnapshotPlatform> get(
      [GetOptions options = const GetOptions()]) async {
    final cache = options.source == Source.cache;
    final data = cache ? saved[id] : await server.future;
    if (cache && data == null) {
      throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
    }
    return DocumentSnapshotPlatform(firestore, path, data,
        InternalSnapshotMetadata(hasPendingWrites: false, isFromCache: cache));
  }

  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) {
    writes.add(data);
    return acknowledged();
  }

  @override
  Future<void> update(Map<FieldPath, dynamic> data) {
    writes.add({
      for (final MapEntry(:key, :value) in data.entries)
        key.components.join('.'): value
    });
    return acknowledged();
  }
}

class _Auth extends FirebaseAuthPlatform {
  @override
  FirebaseAuthPlatform delegateFor({required FirebaseApp app}) => this;
  @override
  FirebaseAuthPlatform setInitialValues(
          {InternalUserDetails? currentUser, String? languageCode}) =>
      this;
  // The app then uses the email saved on the phone.
  @override
  UserPlatform? get currentUser => null;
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

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    FirebaseFirestorePlatform.instance = _Store();
    FirebaseAuthPlatform.instance = _Auth();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({'email': 'a@example.com'});
    await LocalStorage.init();
    saved.clear();
    writes.clear();
    server = Completer();
    acknowledged = () async {};
  });

  test('shows the saved copy first, then the server\'s', () async {
    saved['a@example.com'] = record(streak: 3);
    final cubit = UserDataFirebaseCubit();
    final load = cubit.init();
    await tick();
    expect((cubit.state as UserDataFirebaseLoaded).streak, 3);

    server.complete(record(streak: 7));
    await load;
    expect((cubit.state as UserDataFirebaseLoaded).streak, 7);
  });

  test('a check-in shows and is stored at once; its streak waits', () async {
    saved['a@example.com'] = record(streak: 3, active: 4);
    final cubit = UserDataFirebaseCubit();
    final load = cubit.init();
    await tick();
    final save = cubit.saveCheckIn(checkIn);
    await tick();
    expect(cubit.state, isA<UserDataFirebaseLoaded>());
    expect(
        (cubit.state as UserDataFirebaseLoaded)
            .checkIns
            .on(DateTime.now())
            ?.mood,
        3);
    expect(writes.single.keys, [today]);

    // Another phone kept the streak going.
    server.complete(record(streak: 7));
    await Future.wait([load, save]);
    expect(writes[1]['currentStreak'], 8);
    expect(writes[1]['longestStreak'], 8);
    expect(
        (cubit.state as UserDataFirebaseLoaded)
            .checkIns
            .on(DateTime.now())
            ?.mood,
        3);
  });

  test('a refused check-in is taken back', () async {
    saved['a@example.com'] = record(streak: 3);
    server.complete(record(streak: 3));
    final cubit = UserDataFirebaseCubit();
    await cubit.init();
    acknowledged = () async => throw StateError('refused');
    await expectLater(cubit.saveCheckIn(checkIn), throwsStateError);
    final state = cubit.state as UserDataFirebaseLoaded;
    expect(state.checkIns.on(DateTime.now()), isNull);
    expect(state.streak, 3);
  });

  test('offline, a check-in builds on the streak just paid for', () async {
    server.complete(record(streak: 10, active: 2, coins: 60));
    final cubit = UserDataFirebaseCubit();
    await cubit.init();
    acknowledged = () => Completer<void>().future;
    unawaited(cubit.saveStreak());
    unawaited(cubit.saveCheckIn(checkIn));
    await tick();
    expect(writes.last['currentStreak'], 11);
    expect(cubit.prizeMoney, 60 - ScoreEngine.streakCost);
  });

  test('an old record being upgraded offline does not block saving', () async {
    server.complete({'healthProfileCreated': true});
    acknowledged = () => Completer<void>().future;
    final cubit = UserDataFirebaseCubit();
    await cubit.init().timeout(const Duration(seconds: 1));
    await cubit.fresh.timeout(const Duration(seconds: 1));
  });

  test('days that were checked in but never counted still count', () async {
    Map<String, dynamic> interrupted(int active, Map<int, int?> moods) => {
          ...record(streak: 10, active: active),
          'checkIns': {
            for (final MapEntry(:key, :value) in moods.entries)
              daysAgo(key): {'sleep': 7, if (value != null) 'mood': value},
          },
        };
    server.complete(interrupted(2, {1: 3, 0: 4}));
    final cubit = UserDataFirebaseCubit();
    await cubit.init();
    expect((cubit.streak, cubit.longestStreak, cubit.lostStreak), (12, 12, 0));

    // Apple Health alone is not a check-in.
    server = Completer()..complete(interrupted(1, {0: null}));
    await cubit.init();
    expect(cubit.streak, 10);
  });

  test('an answer meant for the previous user is dropped', () async {
    final cubit = UserDataFirebaseCubit();
    final load = cubit.init();
    await tick();
    await LocalStorage.setString('email', 'b@example.com');
    server.complete(record(streak: 9));
    await load;
    expect(cubit.answers, isEmpty);
    expect(cubit.streak, 0);
  });

  test('an OpenAI key is only on for the person who added it', () async {
    await LocalStorage.setString('openAiOwner', 'a@example.com');
    expect(OpenAi.isOn, true);
    await LocalStorage.setString('email', 'b@example.com');
    expect(OpenAi.isOn, false);
  });

  test('the next user never sees the previous one\'s data', () async {
    server.complete(record(streak: 9, coins: 200));
    final cubit = UserDataFirebaseCubit();
    await cubit.init();
    await LocalStorage.setString('email', 'b@example.com');
    server = Completer()..future.ignore();
    server.completeError(
        FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));
    await expectLater(cubit.init(), throwsA(isA<FirebaseException>()));
    expect(cubit.answers, isEmpty);
    expect((cubit.streak, cubit.prizeMoney), (0, 0));
  });
}
