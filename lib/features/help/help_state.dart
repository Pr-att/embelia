part of 'help_cubit.dart';

@immutable
abstract class HelpState {}

class HelpIdle extends HelpState {}

class HelpLoading extends HelpState {}

class HelpLoaded extends HelpState {
  final String answer;

  HelpLoaded(this.answer);
}
