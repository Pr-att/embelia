part of 'user_cubit.dart';

@immutable
abstract class UserState {}

class UserInitial extends UserState {}

class UserLoading extends UserState {}

class UserLoaded extends UserState {
  /// Null when the profile predates the current questions.
  final HealthScore? health;
  final CheckIns checkIns;
  final int streak; // current, day-based
  final int longestStreak;

  /// A streak that just ended and can be saved with coins, or 0.
  final int lostStreak;
  final int prizeMoney; // coins
  final int xp;

  /// Transient: a task completion just happened (drives the Undo snackbar).
  final bool justCompleted;

  /// Transient: non-null when that completion crossed into a new level (drives
  /// the level-up feedback).
  final int? leveledUpTo;

  UserLoaded({
    required this.health,
    this.checkIns = const CheckIns({}),
    required this.streak,
    required this.longestStreak,
    this.lostStreak = 0,
    required this.prizeMoney,
    required this.xp,
    this.justCompleted = false,
    this.leveledUpTo,
  });
}
