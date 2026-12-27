class ChatMessage {
  const ChatMessage(this.text, {required this.fromUser});
  final String text;
  final bool fromUser;
}

/// The AI company itself refused to answer.
class AiRefused implements Exception {}

/// How long to wait for an answer. A bad connection can otherwise leave the
/// user waiting for minutes.
const answerWithin = Duration(seconds: 30);

/// An AI company the assistant can ask.
abstract interface class AiClient {
  /// The reply to [messages], oldest first. Throws [AiRefused] if there won't be
  /// one.
  Future<String> ask(List<ChatMessage> messages, {String? instructions});
}
