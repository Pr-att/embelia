import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'package:embelia/features/account/auth_service.dart';
import 'package:embelia/features/assistant/chat_cubit.dart';
import 'package:embelia/features/assistant/open_ai.dart';
import 'package:embelia/features/post/flower_post.dart';
import 'package:embelia/features/reminders/reminder_service.dart';
import 'package:embelia/features/user/user_repository.dart';
import 'package:embelia/core/logger.dart';

part 'account_state.dart';

class AccountCubit extends Cubit<AccountState> {
  AccountCubit(
      {required AuthService auth,
      required UserRepository users,
      required FlowerPost post,
      required ReminderService reminders,
      required OpenAi openAi,
      required ChatCubit chat})
      : _auth = auth,
        _users = users,
        _post = post,
        _reminders = reminders,
        _openAi = openAi,
        _chat = chat,
        super(AccountIdle());

  final AuthService _auth;
  final UserRepository _users;
  final FlowerPost _post;
  final ReminderService _reminders;
  final OpenAi _openAi;
  final ChatCubit _chat;

  /// Drops what this phone holds of the user, then signs out. Returns false if
  /// they are still signed in.
  Future<bool> signOut() async {
    emit(AccountLoading());
    try {
      _chat.clearChat();
      await _openAi
          .turnOff()
          .catchError((Object e) => logger.e('Removing the key failed: $e'));
      await _reminders.stopAll();
      await _auth.signOut();
      emit(AccountSignedOut());
      return true;
    } catch (e) {
      logger.e('Signing out failed: $e');
      emit(AccountFailed());
      return false;
    }
  }

  /// Deletes the account and signs out. Returns what went wrong, or null.
  Future<String?> deleteAccount({String? password}) async {
    // An earlier sign-out must not read as this one's.
    emit(AccountIdle());
    try {
      // Confirming first means a wrong password deletes nothing.
      if (!await _auth.confirmIdentity(password: password)) return null;
      // The records go first: without the account, the rules would refuse.
      await _post.removeAll();
      await _users.deleteAll(_auth.email!);
      await _auth.deleteAccount();
    } on FirebaseAuthException catch (e) {
      logger.e('Deleting the account failed: ${e.code}');
      return switch (e.code) {
        'wrong-password' ||
        'invalid-credential' =>
          "That password isn't right.",
        'user-mismatch' => 'Choose the account you signed in with.',
        'too-many-requests' => 'Too many tries. Wait a while and try again.',
        _ => _deleteFailed,
      };
    } catch (e) {
      logger.e('Deleting the account failed: $e');
      return _deleteFailed;
    }
    await signOut();
    return null;
  }

  static const _deleteFailed =
      "We couldn't delete your account. Check your connection and try again.";
}
