part of 'user_data_firebase_cubit.dart';

@immutable
abstract class UserDataFirebaseState {}

class UserDataFirebaseInitial extends UserDataFirebaseState {}

class UserDataFirebaseLoading extends UserDataFirebaseState {}

class UserDataFirebaseLoaded extends UserDataFirebaseState {
  /// Null when the profile predates the current questions.
  final HealthScore? health;
  final CheckIns checkIns;
  final int totalTask;
  final int streak; // current, day-based
  final int longestStreak;
  final int prizeMoney; // coins
  final int xp;
  final String taskName;
  final bool isTaskComplete;
  final dynamic time;
  final dynamic currentTime;

  /// Transient: a task completion just happened (drives the Undo snackbar).
  final bool justCompleted;

  /// Transient: non-null when that completion crossed into a new level (drives
  /// the level-up feedback).
  final int? leveledUpTo;

  UserDataFirebaseLoaded({
    required this.health,
    this.checkIns = const CheckIns({}),
    required this.totalTask,
    required this.streak,
    required this.longestStreak,
    required this.prizeMoney,
    required this.xp,
    required this.taskName,
    required this.isTaskComplete,
    required this.time,
    required this.currentTime,
    this.justCompleted = false,
    this.leveledUpTo,
  });
}

class UserDataFirebaseError extends UserDataFirebaseState {
  final String message;

  UserDataFirebaseError({required this.message});
}
