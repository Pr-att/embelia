import 'dart:convert';
import 'dart:math';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'package:embelia/features/account/auth_service.dart';
import 'package:embelia/features/assistant/ai_client.dart';
import 'package:embelia/features/assistant/open_ai.dart';
import 'package:embelia/features/assistant/prompt.dart';
import 'package:embelia/features/user/user_repository.dart';

export 'package:embelia/features/assistant/ai_client.dart' show ChatMessage;

part 'chat_state.dart';

class ChatCubit extends Cubit<ChatState> {
  ChatCubit(
      {required AiClient gemini,
      required OpenAi openAi,
      required UserRepository users,
      required AuthService auth,
      SpeechToText? speech})
      : _gemini = gemini,
        _openAi = openAi,
        _users = users,
        _auth = auth,
        _speechToText = speech ?? SpeechToText(),
        super(ChatIdle());

  final AiClient _gemini;
  final OpenAi _openAi;
  final UserRepository _users;
  final AuthService _auth;
  final SpeechToText _speechToText;

  /// The conversation so far, oldest first.
  final List<ChatMessage> messages = [];

  /// Bumped by [clearChat] so a reply still in flight can't land in the next
  /// user's conversation.
  int _session = 0;

  /// Longest question that is sent, in characters.
  static const maxQuestion = 1000;

  /// How many messages the AI gets to see. Long chats are where it is easiest to
  /// talk it out of its rules, and every message is sent again each time.
  static const _memory = 20;

  /// Where the part of the conversation starts that the AI gets to see. Moves
  /// past a refused question, or every later one would be refused with it.
  int _start = 0;

  /// Starts over. Also used on sign-out, and when the user picks another AI
  /// company, which must not get to see the earlier conversation.
  void clearChat() {
    _session++;
    _start = 0;
    messages.clear();
    emit(ChatIdle());
  }

  /// Sends [text] to the assistant. [spoken] marks a voice question, whose
  /// reply is read aloud.
  Future<void> send(String text, {bool spoken = false}) {
    messages.add(ChatMessage(String.fromCharCodes(text.runes.take(maxQuestion)),
        fromUser: true));
    return _reply(spoken);
  }

  /// Asks again after an error, without repeating the user's message.
  Future<void> retry() => _reply(false);

  Future<void> _reply(bool spoken) async {
    final session = _session;
    emit(ChatLoading());
    try {
      final rules = assistantRules(await _data());
      if (session != _session) return;
      final answer = await _ask(rules);
      if (session != _session) return;
      // Emergency help gets through whatever else was asked.
      final urgent = answer.contains(RegExp(r'\b(112|14416)\b'));
      final reply = answer.contains(offTopic) && !urgent
          ? offTopicReply
          : answer.replaceAll(offTopic, '').replaceAll('**', '').trim();
      if (reply.isEmpty) throw StateError('empty reply');
      messages.add(ChatMessage(reply, fromUser: false));
      emit(ChatReplied(reply, spoken: spoken));
    } catch (e) {
      debugPrint('Assistant failed: $e');
      if (session != _session) return;
      emit(ChatFailed(e is OpenAiException
          ? e.message
          : "I couldn't reply just now. Check your connection."));
    }
  }

  Future<String> _ask(String rules) async {
    final recent = messages.skip(max(_start, messages.length - _memory));
    try {
      return await _ai
          .ask([...recent.skipWhile((m) => !m.fromUser)], instructions: rules);
    } on AiRefused {
      _start = messages.length + 1; // After our reply to it.
      return refusedReply;
    }
  }

  /// The user's record and tasks as they are now, for the AI. Read from this
  /// phone, which has the latest changes even before the server does.
  Future<String> _data() async {
    final email = _auth.email;
    if (email == null) return '{}';
    try {
      final record = await _users.cached(email) ?? await _users.load(email);
      final tasks = await _users.tasks(email).first;
      return jsonEncode(healthForAi(record ?? {}, tasks, DateTime.now()));
    } catch (e) {
      debugPrint('Could not read the health data for the AI: $e');
      return '{}';
    }
  }

  /// OpenAI if the user added their own key, otherwise Gemini. A key that
  /// fails never falls back to Gemini: the user chose who sees their health
  /// answers.
  AiClient get _ai => _openAi.isOn ? _openAi : _gemini;

  /// Small tasks that fit this person. Empty if the AI couldn't say.
  Future<List<Recommendation>> suggestTasks() async {
    final session = _session;
    try {
      final answer = await _ai.ask(
          const [ChatMessage('Suggest my three tasks.', fromUser: true)],
          instructions: taskRules(await _data()));
      // Someone else may have signed in meanwhile.
      if (session != _session) return [];
      // Models often wrap the JSON in a ```json ... ``` fence or surrounding
      // prose, so take only the array.
      final start = answer.indexOf('[');
      final end = answer.lastIndexOf(']');
      if (start == -1 || end < start) return [];
      return [
        for (final item in jsonDecode(answer.substring(start, end + 1)) as List)
          if (item case {'taskName': final String name}
              when name.trim().isNotEmpty && name.length <= 60)
            (
              name: name.trim(),
              hours: switch (item['taskLength']) {
                final num hours => hours.clamp(1, 12).toDouble(),
                _ => 1.0,
              },
            ),
      ].take(3).toList();
    } catch (e) {
      debugPrint('No task suggestions: $e');
      return [];
    }
  }

  Future<void> startListening() async {
    final available = await _speechToText.initialize(
      // The session can end by itself, for example after a silence.
      onStatus: (status) {
        if (status == SpeechToText.doneStatus) _endListening();
      },
      onError: (_) => _endListening(),
    );
    if (!available) {
      emit(ChatFailed(
          'Voice input is off. Allow the microphone in your phone settings.',
          canRetry: false));
      return;
    }
    emit(ChatListening());
    await _speechToText.listen(onResult: (result) {
      if (state is! ChatListening) return;
      final words = result.recognizedWords;
      if (result.finalResult && words.trim().isNotEmpty) {
        send(words, spoken: true);
      } else {
        emit(ChatListening(words));
      }
    });
  }

  /// Finishes listening and sends what was heard.
  Future<void> stopListening() => _speechToText.stop();

  /// Stops listening and discards what was heard.
  Future<void> cancelListening() async {
    if (state is! ChatListening) return;
    _endListening();
    await _speechToText.cancel();
  }

  void _endListening() {
    if (state is ChatListening) emit(ChatIdle());
  }
}
