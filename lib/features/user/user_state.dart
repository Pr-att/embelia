part of 'user_cubit.dart';

@immutable
abstract class UserState {}

class UserInitial extends UserState {}

class UserLoading extends UserState {}

/// Neither the server nor this phone had the record.
class UserFailed extends UserState {}

class UserLoaded extends UserState {
  /// Null when the profile predates the current questions.
  final HealthScore? health;
  final CheckIns checkIns;
  final int streak;
  final int longestStreak;
  final Cases cases;

  UserLoaded({
    required this.health,
    this.checkIns = const CheckIns({}),
    required this.streak,
    required this.longestStreak,
    this.cases = const Cases({}),
  });
}
