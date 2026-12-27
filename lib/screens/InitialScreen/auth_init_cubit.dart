import 'package:bloc/bloc.dart';
import 'package:embelia/localStorage/local_storage.dart';
import 'package:embelia/routes/router.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

part 'auth_init_state.dart';

class AuthInitCubit extends Cubit<AuthInitState> {
  AuthInitCubit() : super(AuthInitInitial());

  final FirebaseAuth _auth = FirebaseAuth.instance;

  Future<void> signUpUsingEmailPassword(
      {required String email,
      required String password,
      required BuildContext context,
      required String name}) async {
    emit(AuthInitSignUpLoading());
    try {
      await _auth.createUserWithEmailAndPassword(
          email: email, password: password);
      await LocalStorage.setString('email', email);
      await LocalStorage.setString('name', name);
      // Still loading until the next screen is known.
      if (context.mounted) await openApp(context);
      emit(AuthInitSignedUp());
    } catch (e) {
      emit(AuthInitSignedUpError(_message(e)));
    }
  }

  Future<void> signInUsingEmailPassword(
      {required String email,
      required String password,
      required BuildContext context}) async {
    emit(AuthInitSignInLoading());
    try {
      await _auth.signInWithEmailAndPassword(email: email, password: password);
      await LocalStorage.setString('email', email);
      // Still loading until the next screen is known.
      if (context.mounted) await openApp(context);
      emit(AuthInitSignedIn());
    } catch (e) {
      emit(AuthInitSignedInError(_message(e)));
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
