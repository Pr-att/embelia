import 'package:embelia/core/local_storage.dart';
import 'package:embelia/features/account/auth_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeUser implements User {
  @override
  String? displayName;
  @override
  String? get email => 'alex@example.com';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeFirebaseAuth implements FirebaseAuth {
  @override
  final FakeUser currentUser = FakeUser();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('an empty Firebase name does not hide the saved one', () async {
    SharedPreferences.setMockInitialValues({'name': 'Alex Test'});
    final firebase = FakeFirebaseAuth();
    final auth = AuthService(await LocalStorage.open(), auth: firebase);
    for (final empty in [null, '']) {
      firebase.currentUser.displayName = empty;
      expect(auth.displayName, 'Alex Test');
    }
    firebase.currentUser.displayName = 'Sam';
    expect(auth.displayName, 'Sam');
  });
}
