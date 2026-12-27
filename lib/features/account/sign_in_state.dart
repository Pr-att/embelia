part of 'sign_in_cubit.dart';

@immutable
abstract class SignInState {}

class SignInIdle extends SignInState {}

class SignInLoading extends SignInState {}

class SignedIn extends SignInState {}

class SignInFailed extends SignInState {
  final String message;
  SignInFailed(this.message);
}
