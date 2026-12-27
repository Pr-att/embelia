import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../constants.dart';
import '../localStorage/local_storage.dart';
import '../utils/constants.dart';

class UserAuth extends ChangeNotifier {
  static GoogleSignInAccount? _user;
  static String id = "UserAuth";

  dynamic get userEmail =>
      FirebaseAuth.instance.currentUser?.email ??
      _user?.email ??
      LocalStorage.getString('email');

  /// Remembers the name in the user's record for [userName].
  static Future<void> saveName(Object? name) async {
    if (name is String) await LocalStorage.setString('name', name);
  }

  dynamic get userName =>
      FirebaseAuth.instance.currentUser?.displayName ??
      _user?.displayName ??
      LocalStorage.getString('name') ??
      userEmail;

  /// First name-like label for greetings: the saved name, or the part of the
  /// email before the @ when no name is known yet.
  static String get displayName =>
      '${UserAuth().userName ?? 'there'}'.split('@').first.toTitleCase();

  /// Whether this phone has already seen the signed-in user's finished health
  /// profile, so the app can open without asking Firestore first.
  static bool get profileReady =>
      LocalStorage.getString('profileReady') == '${UserAuth().userEmail}';

  static Future<void> setProfileReady(bool ready) => LocalStorage.setString(
      'profileReady', ready ? '${UserAuth().userEmail}' : '');

  set user(GoogleSignInAccount? user) {
    _user = user;
  }

  static final GoogleSignIn googleSignIn = GoogleSignIn(
    // Without this, Google's iOS code closes the app. Null on Android, which
    // doesn't need it.
    clientId: Firebase.app().options.iosClientId,
    scopes: ['email'],
  );

  /// Triggers the native Google account picker.
  ///
  /// Returns the signed-in [GoogleSignInAccount], or `null` if the user
  /// cancelled the picker. Throws if sign-in genuinely fails, so callers can
  /// surface the error instead of silently treating a failure as success.
  static Future<GoogleSignInAccount?> signInWithGoogle() async {
    final account = await googleSignIn.signIn();
    if (account == null) return null; // user dismissed the picker
    // Exchange the Google credential for a Firebase credential so that
    // FirebaseAuth.currentUser is populated — the Firestore security rules
    // require request.auth != null.
    await FirebaseAuth.instance
        .signInWithCredential(await _credential(account));
    _user = account;
    return _user;
  }

  /// Off unless built with --dart-define=APPLE_SIGN_IN=true, because Apple only
  /// allows it for paid developer accounts. The README lists the other steps.
  static bool get appleSupported =>
      const bool.fromEnvironment('APPLE_SIGN_IN') &&
      defaultTargetPlatform == TargetPlatform.iOS;

  static AppleAuthProvider get _apple => AppleAuthProvider()
    ..addScope('email')
    ..addScope('name');

  /// Returns false if the user cancelled.
  static Future<bool> signInWithApple() async {
    try {
      await FirebaseAuth.instance.signInWithProvider(_apple);
      return true;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'canceled') return false;
      rethrow;
    }
  }

  static Future<AuthCredential> _credential(GoogleSignInAccount account) async {
    final googleAuth = await account.authentication;
    return GoogleAuthProvider.credential(
      accessToken: googleAuth.accessToken,
      idToken: googleAuth.idToken,
    );
  }

  static bool _uses(String provider) =>
      FirebaseAuth.instance.currentUser?.providerData
          .any((p) => p.providerId == provider) ??
      false;

  static bool get hasPassword => _uses(EmailAuthProvider.PROVIDER_ID);
  static bool get hasApple => _uses(AppleAuthProvider.PROVIDER_ID);

  /// Deletes everything stored for the signed-in user, then the account.
  /// Without a [password] they confirm with Apple or Google. Returns false if
  /// they cancelled that.
  static Future<bool> deleteAccount({String? password}) async {
    final user = FirebaseAuth.instance.currentUser!;
    // Firebase wants a fresh sign-in before it deletes an account. Doing that
    // first means a wrong password deletes nothing.
    if (password != null) {
      await user.reauthenticateWithCredential(
          EmailAuthProvider.credential(email: user.email!, password: password));
    } else if (hasApple) {
      final String? code;
      try {
        code = (await user.reauthenticateWithProvider(_apple))
            .additionalUserInfo
            ?.authorizationCode;
      } on FirebaseAuthException catch (e) {
        if (e.code == 'canceled') return false;
        rethrow;
      }
      // Apple requires this. Failing here must not keep the user's data.
      try {
        if (code != null) {
          await FirebaseAuth.instance.revokeTokenWithAuthorizationCode(code);
        }
      } catch (e) {
        logger.e('Apple did not end the sign-in: $e');
      }
    } else {
      // Otherwise it reuses the last account without asking.
      await googleSignIn.signOut();
      final account = await googleSignIn.signIn();
      if (account == null) return false;
      await user.reauthenticateWithCredential(await _credential(account));
    }
    // The records go first: without the account, the rules would refuse.
    final db = FirebaseFirestore.instance;
    final record = db.collection('users').doc(user.email);
    while (true) {
      final tasks = await record
          .collection('totalTask')
          .limit(500)
          .get(const GetOptions(source: Source.server));
      if (tasks.docs.isEmpty) break;
      final batch = db.batch();
      for (final task in tasks.docs) {
        batch.delete(task.reference);
      }
      await batch.commit();
    }
    await record.delete();
    await user.delete();
    return true;
  }

  Future<bool> checkLogin() async => await googleSignIn.isSignedIn();

  /// Resolves once Firebase has restored any persisted session, returning true
  /// when a Firebase user is signed in. This — not Google's local sign-in state
  /// or a stored email — is what the Firestore security rules check
  /// (request.auth != null).
  static Future<bool> isSignedIn() async =>
      (await FirebaseAuth.instance.authStateChanges().first) != null;

  Future signOutFromGoogle() async {
    if (await checkLogin()) {
      await googleSignIn.signOut();
    }
    await FirebaseAuth.instance.signOut();
    _user = null;
  }
}
