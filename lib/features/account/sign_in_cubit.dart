import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'package:embelia/features/account/auth_service.dart';
import 'package:embelia/core/logger.dart';

part 'sign_in_state.dart';

class SignInCubit extends Cubit<SignInState> {
  SignInCubit(this._auth) : super(SignInIdle());

  final AuthService _auth;

  /// Forgets the last attempt, for when the sign-in screen is shown again.
  void reset() => emit(SignInIdle());

  Future<void> signIn(String email, String password) => _run(() async {
        await _auth.signIn(email, password);
        return true;
      }, _message);

  Future<void> signUp(String name, String email, String password) =>
      _run(() async {
        await _auth.signUp(name, email, password);
        return true;
      }, _message);

  Future<void> google() => _with('Google', _auth.signInWithGoogle);

  Future<void> apple() => _with('Apple', _auth.signInWithApple);

  Future<void> _with(String provider, Future<bool> Function() signIn) =>
      _run(signIn, (e) {
        logger.e('$provider sign-in failed: $e');
        return e is FirebaseAuthException &&
                e.code == 'account-exists-with-different-credential'
            ? 'That email already has an account. Sign in the way you did before.'
            : "$provider sign-in didn't work. Please try again.";
      });

  /// [signIn] says false if the user cancelled.
  Future<void> _run(
      Future<bool> Function() signIn, String Function(Object) message) async {
    emit(SignInLoading());
    try {
      emit(await signIn() ? SignedIn() : SignInIdle());
    } catch (e) {
      emit(SignInFailed(message(e)));
    }
  }

  String _message(Object e) =>
      switch (e is FirebaseAuthException ? e.code : '') {
        'email-already-in-use' => 'That email already has an account',
        'invalid-email' => 'Enter a valid email',
        'weak-password' => 'Choose a stronger password',
        // Firebase now reports invalid-credential for both of the older codes.
        'invalid-credential' ||
        'user-not-found' ||
        'wrong-password' =>
          'Email or password is incorrect',
        'network-request-failed' => 'No connection. Check your internet.',
        'too-many-requests' => 'Too many attempts. Try again in a few minutes.',
        _ => 'Something went wrong. Please try again.',
      };
}
