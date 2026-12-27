import 'dart:convert';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'package:embelia/features/account/auth_service.dart';
import 'package:embelia/features/assistant/ai_client.dart';
import 'package:embelia/features/assistant/open_ai.dart';
import 'package:embelia/features/health/check_ins.dart';
import 'package:embelia/features/health/health_score.dart';
import 'package:embelia/features/health/heart_score.dart';
import 'package:embelia/features/user/user_repository.dart';

export 'package:embelia/features/assistant/ai_client.dart' show ChatMessage;

part 'chat_state.dart';

/// What the AI may see of the user's record. Only what is picked here leaves
/// the phone.
Map<String, dynamic> healthForAi(Map<String, dynamic> record) {
  // Without the check-ins: data from the phone's health app must never reach
  // the AI.
  final health = HealthScore.from({...record}..remove(CheckIns.field));
  return {
    "age": "${record['Age']} years",
    "alcoholConsumption": record['Alcohol Consumption'],
    "avgHoursOfSleep": record['Avg. Hours of Sleep'],
    "diet": record['Diet'],
    "gender": record['Gender'],
    "height": "${record['Height']} cm",
    "conditionsToldByADoctor": record[HeartScore.conditionsField],
    "weeklyActivityMinutes": record['Weekly Activity Minutes'],
    "fruitAndVegPortions": record['Fruit and Vegetables'],
    "smokingHabits": record['Smoking Habits'],
    "weight": record['Weight'],
    if (health != null)
      "habitScoresOutOf100": {for (final p in health.parts) p.name: p.points},
  };
}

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
  Map<String, dynamic> _health = {};

  /// The conversation so far, oldest first.
  final List<ChatMessage> messages = [];

  /// Bumped by [reset] so a reply still in flight can't land in the next
  /// user's conversation.
  int _session = 0;

  /// Forgets the conversation and health data. Call when the user signs out.
  void reset() {
    _health = {};
    clearChat();
  }

  /// Starts over. Also used when the user picks another AI company, which must
  /// not get to see the earlier conversation.
  void clearChat() {
    _session++;
    messages.clear();
    emit(ChatIdle());
  }

  /// Sends [text] to the assistant. [spoken] marks a voice question, whose
  /// reply is read aloud.
  Future<void> send(String text, {bool spoken = false}) {
    messages.add(ChatMessage(text, fromUser: true));
    return _reply(spoken);
  }

  /// Asks again after an error, without repeating the user's message.
  Future<void> retry() => _reply(false);

  Future<void> _reply(bool spoken) async {
    final session = _session;
    emit(ChatLoading());
    try {
      final answer = await _ai.ask(
        messages,
        instructions:
            'You are the health assistant in the Embelia app. Only answer '
            'questions about physical and mental health or closely related '
            'topics, and politely decline anything else. Reply in plain text '
            'without markdown, in a few short sentences. If the user may be in '
            'danger, tell them to contact local emergency services now. '
            "The user's health profile, to use when relevant: $_health",
      );
      if (session != _session) return;
      final reply = answer.replaceAll('**', '').trim();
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

  /// OpenAI if the user added their own key, otherwise Gemini. A key that
  /// fails never falls back to Gemini: the user chose who sees their health
  /// answers.
  AiClient get _ai => _openAi.isOn ? _openAi : _gemini;

  /// Small tasks that fit this person. Empty if the AI couldn't say.
  Future<List<Recommendation>> suggestTasks() async {
    try {
      final prompt = '''
You are a warm, encouraging wellness coach. Here is someone's health profile:

$_health

Work out which three habits would help this person most, then turn each into one
small task they can finish today. Choose tasks that suit their age, sleep,
activity, diet, habits and any conditions, and that are safe for them.

For each task provide:
- "taskName": 2 to 6 everyday words, starting with a verb, like a friend's
  suggestion. One simple action, with a number only if it helps. No medical or
  technical words. Never mention a condition, diagnosis or drug, because other
  people may see the screen.
- "taskLength": how many hours from now they have to do it, as a whole number
  from 1 to 12. Allow enough time for the task to fit into their day.

Good names: "Skip one cigarette today", "Walk for 10 minutes",
"Text a friend you miss", "Put your phone away by 10".
Bad names: "Initiate a smoking cessation protocol", "Practice sleep hygiene".
Write new ones that fit this person instead of copying the good names.

Return ONLY a raw JSON array of exactly three tasks in this shape, with no
markdown, code fences, comments or other text:
[{"taskName": "...", "taskLength": 3}, {"taskName": "...", "taskLength": 8}, {"taskName": "...", "taskLength": 1}]
''';
      final answer = await _ai.ask([ChatMessage(prompt, fromUser: true)]);
      // Models often wrap the JSON in a ```json ... ``` fence or surrounding
      // prose, so take only the array.
      final start = answer.indexOf('[');
      final end = answer.lastIndexOf(']');
      if (start == -1 || end < start) return [];
      return [
        for (final item in jsonDecode(answer.substring(start, end + 1)) as List)
          if (item case {'taskName': final Object name}
              when '$name'.trim().isNotEmpty)
            (
              name: '$name',
              hours: switch (item['taskLength']) {
                final num hours => hours.toDouble(),
                _ => 1.0,
              },
            ),
      ];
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

  Future<void> loadHealthProfile() async {
    final email = _auth.email;
    if (email == null) return;
    final record = await _users.load(email);
    if (record != null) _health = healthForAi(record);
  }
}
