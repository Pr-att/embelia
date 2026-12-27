part of 'chat_bot_cubit.dart';

@immutable
sealed class ChatBotState {}

final class ChatBotInitial extends ChatBotState {}

final class ChatBotListening extends ChatBotState {
  /// What has been heard so far.
  final String words;

  ChatBotListening([this.words = '']);
}

final class ChatBotLoading extends ChatBotState {}

final class ChatBotLoaded extends ChatBotState {
  final String message;

  /// The question was asked by voice, so read the reply aloud.
  final bool spoken;

  ChatBotLoaded(this.message, {this.spoken = false});
}

final class ChatBotError extends ChatBotState {
  final String message;

  final bool canRetry;

  ChatBotError(this.message, {this.canRetry = true});
}
