class ChatMessage {
  const ChatMessage(this.text, {required this.fromUser});
  final String text;
  final bool fromUser;
}

/// An AI company the assistant can ask.
abstract interface class AiClient {
  /// The reply to [messages], oldest first.
  Future<String> ask(List<ChatMessage> messages, {String? instructions});
}
