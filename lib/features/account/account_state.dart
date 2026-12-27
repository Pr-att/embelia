part of 'account_cubit.dart';

@immutable
abstract class AccountState {}

class AccountIdle extends AccountState {}

class AccountLoading extends AccountState {}

class AccountSignedOut extends AccountState {}

class AccountFailed extends AccountState {}
