import 'package:embelia/features/account/account_cubit.dart';
import 'package:embelia/features/account/auth_service.dart';
import 'package:embelia/features/account/sign_in_cubit.dart';
import 'package:embelia/features/assistant/chat_cubit.dart';
import 'package:embelia/features/assistant/open_ai.dart';
import 'package:embelia/features/post/flower_post.dart';
import 'package:embelia/features/reminders/reminder_service.dart';
import 'package:embelia/features/user/user_repository.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';

/// Everything the cubits did, in order.
final calls = <String>[];

class FakeAuth implements AuthService {
  bool confirms = true;
  Object? confirmError, signInError, signOutError;

  @override
  String? get email => 'a@b.com';

  @override
  Future<bool> confirmIdentity({String? password}) async {
    calls.add('confirm $password');
    if (confirmError case final e?) throw e;
    return confirms;
  }

  @override
  Future<void> deleteAccount() async => calls.add('delete account');

  @override
  Future<void> signOut() async {
    if (signOutError case final e?) throw e;
    calls.add('sign out');
  }

  @override
  Future<void> signIn(String email, String password) async {
    if (signInError case final e?) throw e;
  }

  @override
  Future<bool> signInWithGoogle() async {
    if (signInError case final e?) throw e;
    return confirms;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class FakeUsers implements UserRepository {
  Object? error;

  @override
  Future<void> deleteAll(String email) async {
    if (error case final e?) throw e;
    calls.add('delete records $email');
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class FakePost implements FlowerPost {
  @override
  Future<void> removeAll() async => calls.add('delete pairs');

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class FakeReminders implements ReminderService {
  @override
  Future<void> stopAll() async => calls.add('stop reminders');

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class FakeOpenAi implements OpenAi {
  @override
  Future<void> turnOff() async => calls.add('forget key');

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class FakeChat implements ChatCubit {
  @override
  void clearChat() => calls.add('forget chat');

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

const _leaving = ['forget chat', 'forget key', 'stop reminders', 'sign out'];

void main() {
  late FakeAuth auth;
  late FakeUsers users;
  late AccountCubit account;

  setUp(() {
    calls.clear();
    auth = FakeAuth();
    users = FakeUsers();
    account = AccountCubit(
        auth: auth,
        users: users,
        post: FakePost(),
        reminders: FakeReminders(),
        openAi: FakeOpenAi(),
        chat: FakeChat());
  });

  test('deleting confirms first, then removes records before the account',
      () async {
    expect(await account.deleteAccount(password: 'secret12'), isNull);
    expect(calls, [
      'confirm secret12',
      'delete pairs',
      'delete records a@b.com',
      'delete account',
      ..._leaving,
    ]);
    expect(account.state, isA<AccountSignedOut>());
  });

  test('cancelling the confirmation does nothing, even after a sign-out',
      () async {
    await account.signOut();
    calls.clear();
    auth.confirms = false;
    expect(await account.deleteAccount(), isNull);
    expect(calls, ['confirm null']);
    expect(account.state, isA<AccountIdle>());
  });

  test('a wrong password deletes nothing', () async {
    auth.confirmError = FirebaseAuthException(code: 'wrong-password');
    expect(await account.deleteAccount(password: 'x'),
        "That password isn't right.");
    expect(calls, ['confirm x']);
  });

  test('records that cannot be deleted keep the account', () async {
    users.error = Exception('offline');
    expect(await account.deleteAccount(password: 'x'), contains("couldn't"));
    expect(calls, ['confirm x', 'delete pairs']);
  });

  test('a failed sign-out keeps the user in', () async {
    auth.signOutError = Exception('offline');
    expect(await account.signOut(), isFalse);
    expect(account.state, isA<AccountFailed>());
  });

  test('signing in says so, and says why it did not work', () async {
    final cubit = SignInCubit(auth);
    await cubit.signIn('a@b.com', 'password');
    expect(cubit.state, isA<SignedIn>());
    auth.signInError = FirebaseAuthException(code: 'invalid-credential');
    await cubit.signIn('a@b.com', 'password');
    expect((cubit.state as SignInFailed).message,
        'Email or password is incorrect');
    await cubit.google();
    expect((cubit.state as SignInFailed).message,
        "Google sign-in didn't work. Please try again.");
  });

  test('a cancelled provider sign-in is not an error', () async {
    auth.confirms = false;
    final cubit = SignInCubit(auth);
    await cubit.google();
    expect(cubit.state, isA<SignInIdle>());
  });
}
