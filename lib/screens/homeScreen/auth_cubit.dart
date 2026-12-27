import 'package:bloc/bloc.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../authentication/user_auth.dart';
import '../../localStorage/local_storage.dart';
import '../../routes/router.dart';
import '../../utils/constants.dart';

part 'auth_state.dart';

class AuthCubit extends Cubit<AuthState> {
  AuthCubit() : super(AuthInitial());

  Future<void> signOut(BuildContext context) async {
    emit(AuthLoading());
    try {
      await UserAuth().signOutFromGoogle();
      await LocalStorage.clear();
      emit(AuthSignOut());
      if (context.mounted) {
        GoRouter.of(context).goNamed(MyAppRouteConstants.initialScreen);
      }
    } catch (e) {
      emit(AuthError(e.toString()));
    }
  }

  /// Deletes the account and leaves. Returns what went wrong, or null.
  Future<String?> deleteAccount(BuildContext context,
      {String? password,
      required Future<void> Function() beforeLeaving}) async {
    try {
      if (!await UserAuth.deleteAccount(password: password)) return null;
    } on FirebaseAuthException catch (e) {
      logger.e('Deleting the account failed: ${e.code}');
      return switch (e.code) {
        'wrong-password' ||
        'invalid-credential' =>
          "That password isn't right.",
        'user-mismatch' => 'Choose the Google account you signed in with.',
        'too-many-requests' => 'Too many tries. Wait a while and try again.',
        _ => _deleteFailed,
      };
    } catch (e) {
      logger.e('Deleting the account failed: $e');
      return _deleteFailed;
    }
    await beforeLeaving();
    if (context.mounted) await signOut(context);
    return null;
  }

  static const _deleteFailed =
      "We couldn't delete your account. Check your connection and try again.";
}
