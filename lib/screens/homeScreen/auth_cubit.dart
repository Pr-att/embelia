import 'package:bloc/bloc.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../authentication/user_auth.dart';
import '../../localStorage/local_storage.dart';
import '../../routes/router.dart';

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
}
