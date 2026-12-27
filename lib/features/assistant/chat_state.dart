part of 'chat_cubit.dart';

@immutable
sealed class ChatState {}

final class ChatIdle extends ChatState {}

final class ChatListening extends ChatState {
  /// What has been heard so far.
  final String words;

  ChatListening([this.words = '']);
}

final class ChatLoading extends ChatState {}

final class ChatReplied extends ChatState {
  final String message;

  /// The question was asked by voice, so read the reply aloud.
  final bool spoken;

  ChatReplied(this.message, {this.spoken = false});
}

final class ChatFailed extends ChatState {
  final String message;

  final bool canRetry;

  ChatFailed(this.message, {this.canRetry = true});
}
