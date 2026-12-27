import 'dart:convert';

import 'package:bloc/bloc.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:embelia/authentication/user_auth.dart';
import 'package:embelia/geminiAI/secrets.dart';
import 'package:embelia/utils/check_ins.dart';
import 'package:embelia/utils/health_score.dart';
import 'package:embelia/utils/heart_score.dart';
import 'package:flutter/material.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'open_ai.dart';

part 'chat_bot_state.dart';

class ChatMessage {
  const ChatMessage(this.text, {required this.fromUser});
  final String text;
  final bool fromUser;
}

class ChatBotCubit extends Cubit<ChatBotState> {
  final SpeechToText _speechToText = SpeechToText();
  Map<String, dynamic> userData = {};

  /// The conversation so far, oldest first.
  final List<ChatMessage> messages = [];

  /// Bumped by [reset] so a reply still in flight can't land in the next
  /// user's conversation.
  int _session = 0;
  ChatBotCubit() : super(ChatBotInitial());

  /// Forgets the conversation and health data. Call when the user signs out.
  void reset() {
    userData = {};
    clearChat();
  }

  /// Starts over. Also used when the user picks another AI company, which must
  /// not get to see the earlier conversation.
  void clearChat() {
    _session++;
    messages.clear();
    emit(ChatBotInitial());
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
    emit(ChatBotLoading());
    try {
      final answer = await _ask(
        messages,
        instructions:
            'You are the health assistant in the Embelia app. Only answer '
            'questions about physical and mental health or closely related '
            'topics, and politely decline anything else. Reply in plain text '
            'without markdown, in a few short sentences. If the user may be in '
            'danger, tell them to contact local emergency services now. '
            "The user's health profile, to use when relevant: $userData",
      );
      if (session != _session) return;
      final reply = answer.replaceAll('**', '').trim();
      if (reply.isEmpty) throw StateError('empty reply');
      messages.add(ChatMessage(reply, fromUser: false));
      emit(ChatBotLoaded(reply, spoken: spoken));
    } catch (e) {
      debugPrint('Assistant failed: $e');
      if (session != _session) return;
      emit(ChatBotError(e is OpenAiException
          ? e.message
          : "I couldn't reply just now. Check your connection."));
    }
  }

  /// Asks OpenAI if the user added their own key, otherwise Gemini. A key that
  /// fails never falls back to Gemini: the user chose who sees their health
  /// answers.
  Future<String> _ask(List<ChatMessage> messages,
      {String? instructions}) async {
    if (OpenAi.isOn) {
      return OpenAi.ask([
        for (final m in messages) (text: m.text, fromUser: m.fromUser),
      ], instructions: instructions);
    }
    final model = GenerativeModel(
      model: 'gemini-2.5-flash',
      apiKey: apiKey,
      systemInstruction:
          instructions == null ? null : Content.system(instructions),
    );
    final response = await model.generateContent([
      for (final m in messages)
        m.fromUser ? Content.text(m.text) : Content.model([TextPart(m.text)]),
    ]);
    return response.text ?? '';
  }

  Future<Map<String, dynamic>> getRecommendationTasks() async {
    try {
      final prompt = '''
You are a warm, encouraging wellness coach. Here is someone's health profile:

$userData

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
      Map<String, dynamic> task = {};
      await _ask([ChatMessage(prompt, fromUser: true)]).then((value) async {
        // gemini-2.5-flash is a thinking model and often wraps the JSON in a
        // ```json ... ``` fence or surrounding prose; pull out the array so
        // jsonDecode doesn't throw on otherwise-valid output.
        final jsonString = _extractJsonArray(value);
        if (jsonString == null) return;
        final List<dynamic> jsonList = jsonDecode(jsonString);

        // Skip items with a null/blank taskName so it never becomes the literal
        // string "null" (which would slip past the empty-name guard and write a
        // junk doc). Keep the output index contiguous so the home-screen loop's
        // containsKey('taskName$i') termination still works.
        int added = 0;
        for (final item in jsonList) {
          final name = item['taskName'];
          if (name == null || name.toString().trim().isEmpty) continue;
          task.addAll({
            "taskName$added": name.toString(),
            "taskLength$added": item['taskLength'],
          });
          added++;
        }
      });
      return task;
    } catch (e) {
      debugPrint(e.toString());
    }
    return {};
  }

  /// Extracts the first top-level JSON array from a model response, tolerating
  /// markdown code fences and stray text around it. Returns null if none found.
  String? _extractJsonArray(String? text) {
    if (text == null) return null;
    final start = text.indexOf('[');
    final end = text.lastIndexOf(']');
    if (start == -1 || end == -1 || end < start) return null;
    return text.substring(start, end + 1);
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
      emit(ChatBotError(
          'Voice input is off. Allow the microphone in your phone settings.',
          canRetry: false));
      return;
    }
    emit(ChatBotListening());
    await _speechToText.listen(onResult: (result) {
      if (state is! ChatBotListening) return;
      final words = result.recognizedWords;
      if (result.finalResult && words.trim().isNotEmpty) {
        send(words, spoken: true);
      } else {
        emit(ChatBotListening(words));
      }
    });
  }

  /// Finishes listening and sends what was heard.
  Future<void> stopListening() => _speechToText.stop();

  /// Stops listening and discards what was heard.
  Future<void> cancelListening() async {
    if (state is! ChatBotListening) return;
    _endListening();
    await _speechToText.cancel();
  }

  void _endListening() {
    if (state is ChatBotListening) emit(ChatBotInitial());
  }

  Future<void> getUserDataForGemini() async {
    await FirebaseFirestore.instance
        .collection('users')
        .doc(UserAuth().userEmail)
        .get()
        .then((value) {
      if (!value.exists) return;
      final age = value.data()!['Age'];
      final alcoholConsumption = value.data()!['Alcohol Consumption'];
      final avgHoursOfSleep = value.data()!['Avg. Hours of Sleep'];
      final diet = value.data()!['Diet'];
      // Without the check-ins: Apple Health data must never reach the AI.
      final health =
          HealthScore.from({...value.data()!}..remove(CheckIns.field));
      final gender = value.data()!['Gender'];
      final height = value.data()!['Height'];
      final conditions = value.data()![HeartScore.conditionsField];
      final smokingHabits = value.data()!['Smoking Habits'];
      final weight = value.data()!['Weight'];
      userData.addAll({
        "age": "$age years",
        "alcoholConsumption": alcoholConsumption,
        "avgHoursOfSleep": avgHoursOfSleep,
        "diet": diet,
        "gender": gender,
        "height": "$height cm",
        "conditionsToldByADoctor": conditions,
        "weeklyActivityMinutes": value.data()!['Weekly Activity Minutes'],
        "fruitAndVegPortions": value.data()!['Fruit and Vegetables'],
        "smokingHabits": smokingHabits,
        "weight": weight,
        if (health != null)
          "habitScoresOutOf100": {
            for (final p in health.parts) p.name: p.points
          },
      });
    });
  }
}
