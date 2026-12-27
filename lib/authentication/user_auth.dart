import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../constants.dart';
import '../localStorage/local_storage.dart';

class UserAuth extends ChangeNotifier {
  static GoogleSignInAccount? _user;
  static String id = "UserAuth";

  dynamic get userEmail =>
      FirebaseAuth.instance.currentUser?.email ??
      _user?.email ??
      LocalStorage.getString('email');

  Future<void> getUserName() async {
    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(userEmail)
        .get();
    if (!snapshot.exists) return;
    final name = snapshot.data()?['name'];
    if (name is String) {
      await LocalStorage.setString('name', name);
    }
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

  static GoogleSignIn googleSignIn = GoogleSignIn(
    scopes: [
      'email',
      'https://www.googleapis.com/auth/contacts.readonly',
    ],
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
    final googleAuth = await account.authentication;
    final credential = GoogleAuthProvider.credential(
      accessToken: googleAuth.accessToken,
      idToken: googleAuth.idToken,
    );
    await FirebaseAuth.instance.signInWithCredential(credential);
    _user = account;
    return _user;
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
