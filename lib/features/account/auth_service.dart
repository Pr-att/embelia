import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'package:embelia/core/format.dart';
import 'package:embelia/core/local_storage.dart';
import 'package:embelia/core/logger.dart';

class AuthService {
  AuthService(this._storage, {FirebaseAuth? auth, GoogleSignIn? google})
      : _givenAuth = auth,
        _givenGoogle = google;

  final LocalStorage _storage;
  final FirebaseAuth? _givenAuth;
  final GoogleSignIn? _givenGoogle;

  late final FirebaseAuth _auth = _givenAuth ?? FirebaseAuth.instance;
  late final GoogleSignIn _google = _givenGoogle ??
      GoogleSignIn(
        // Without this, Google's iOS code closes the app. Null on Android,
        // which doesn't need it.
        clientId: Firebase.app().options.iosClientId,
        scopes: ['email'],
      );

  GoogleSignInAccount? _googleUser;

  String? get email =>
      _auth.currentUser?.email ??
      _googleUser?.email ??
      _storage.getString('email');

  /// Only while there is a session.
  String get uid => _auth.currentUser!.uid;

  /// The user's full name, or their email when no name is known.
  String get name => [
        // Android gives an empty name, not null, to email accounts.
        _auth.currentUser?.displayName,
        _googleUser?.displayName,
        _storage.getString('name'),
        email,
      ].firstWhere((n) => n != null && n.isNotEmpty, orElse: () => '')!;

  /// First name-like label for greetings: the saved name, or the part of the
  /// email before the @ when no name is known yet.
  String get displayName =>
      (name.isEmpty ? 'there' : name).split('@').first.toTitleCase();

  /// Whether this phone has already seen the signed-in user's finished health
  /// profile, so the app can open without asking Firestore first.
  bool get profileReady => _storage.getString('profileReady') == '$email';

  Future<void> setProfileReady(bool ready) =>
      _storage.setString('profileReady', ready ? '$email' : '');

  /// Remembers the name in the user's record for [name].
  Future<void> rememberName(Object? name) async {
    if (name is String) await _storage.setString('name', name);
  }

  /// Whether Firebase has a session right now. [email] can't say: it falls
  /// back to a stored one.
  bool get hasSession => _auth.currentUser != null;

  /// Resolves once Firebase has restored any persisted session, returning true
  /// when a Firebase user is signed in. This — not Google's local sign-in state
  /// or a stored email — is what the Firestore security rules check
  /// (request.auth != null).
  Future<bool> isSignedIn() async =>
      (await _auth.authStateChanges().first) != null;

  Future<void> signIn(String email, String password) async {
    await _auth.signInWithEmailAndPassword(email: email, password: password);
    await _storage.setString('email', email);
  }

  Future<void> signUp(String name, String email, String password) async {
    await _auth.createUserWithEmailAndPassword(
        email: email, password: password);
    await _storage.setString('email', email);
    await _storage.setString('name', name);
  }

  /// Returns false if the user cancelled the account picker. Throws if sign-in
  /// genuinely fails, so callers can surface the error.
  Future<bool> signInWithGoogle() async {
    final account = await _google.signIn();
    if (account == null) return false;
    // Exchange the Google credential for a Firebase credential so that
    // FirebaseAuth.currentUser is populated — the Firestore security rules
    // require request.auth != null.
    await _auth.signInWithCredential(await _credential(account));
    _googleUser = account;
    await _remember();
    return true;
  }

  /// Off unless built with --dart-define=APPLE_SIGN_IN=true, because Apple only
  /// allows it for paid developer accounts. The README lists the other steps.
  bool get appleSupported =>
      const bool.fromEnvironment('APPLE_SIGN_IN') &&
      defaultTargetPlatform == TargetPlatform.iOS;

  AppleAuthProvider get _apple => AppleAuthProvider()
    ..addScope('email')
    ..addScope('name');

  /// Returns false if the user cancelled.
  Future<bool> signInWithApple() async {
    try {
      await _auth.signInWithProvider(_apple);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'canceled') return false;
      rethrow;
    }
    await _remember();
    return true;
  }

  Future<void> _remember() async {
    if (email case final email?) await _storage.setString('email', email);
    if (name.isNotEmpty) await _storage.setString('name', name);
  }

  Future<AuthCredential> _credential(GoogleSignInAccount account) async {
    final googleAuth = await account.authentication;
    return GoogleAuthProvider.credential(
      accessToken: googleAuth.accessToken,
      idToken: googleAuth.idToken,
    );
  }

  bool _uses(String provider) =>
      _auth.currentUser?.providerData.any((p) => p.providerId == provider) ??
      false;

  bool get hasPassword => _uses(EmailAuthProvider.PROVIDER_ID);
  bool get usesApple => _uses(AppleAuthProvider.PROVIDER_ID);

  /// Firebase wants a fresh sign-in before it deletes an account. Without a
  /// [password] they confirm with Apple or Google. Returns false if they
  /// cancelled that.
  Future<bool> confirmIdentity({String? password}) async {
    final user = _auth.currentUser!;
    if (password != null) {
      await user.reauthenticateWithCredential(
          EmailAuthProvider.credential(email: user.email!, password: password));
    } else if (usesApple) {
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
        if (code != null) await _auth.revokeTokenWithAuthorizationCode(code);
      } catch (e) {
        logger.e('Apple did not end the sign-in: $e');
      }
    } else {
      // Otherwise it reuses the last account without asking.
      await _google.signOut();
      final account = await _google.signIn();
      if (account == null) return false;
      await user.reauthenticateWithCredential(await _credential(account));
    }
    return true;
  }

  /// Deletes only the Firebase account. Call [confirmIdentity] first.
  Future<void> deleteAccount() => _auth.currentUser!.delete();

  Future<void> signOut() async {
    if (await _google.isSignedIn()) await _google.signOut();
    await _auth.signOut();
    _googleUser = null;
    await _storage.clear();
  }
}
