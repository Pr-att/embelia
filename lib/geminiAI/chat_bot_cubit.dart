import 'dart:convert';

import 'package:bloc/bloc.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:embelia/authentication/user_auth.dart';
import 'package:embelia/geminiAI/secrets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

part 'chat_bot_state.dart';

class ChatBotCubit extends Cubit<ChatBotState> {
  final SpeechToText _speechToText = SpeechToText();
  Map<String, dynamic> userData = {};
  String lastWords = '';
  ChatBotCubit() : super(ChatBotInitial());

  Future<String?> main(String apiKey, lastWords) async {
    emit(ChatBotLoading());
    try {
      final model = GenerativeModel(model: 'gemini-2.5-flash', apiKey: apiKey);
      final prompt = lastWords +
          " " +
          "(Please answer only if the question is related to physical and mental health or similar topics.)" +
          " " +
          "(This is the UserData: $userData, if you want to use it.)";
      final content = [Content.text(prompt)];
      debugPrint("Prompt: $prompt");
      await model.generateContent(content).then((value) {
        emit(ChatBotLoaded(value.text ?? ""));
        return value.text;
      });
    } catch (e) {
      emit(ChatBotError(e.toString()));
    }
    return null;
  }

  Future<Map<String, dynamic>> getRecommendationTasks() async {
    try {
      final model = GenerativeModel(model: 'gemini-2.5-flash', apiKey: apiKey);
      final prompt = '''
You are a board-certified health and wellness expert with clinical training in
preventive medicine, exercise physiology, nutrition, sleep science, and
behavioral and mental health. Carefully analyze the following individual's
health profile and identify their most significant modifiable risk factors and
deficits:

$userData

Based on that clinical analysis, prescribe exactly three (3) high-impact,
evidence-based wellness tasks that together target this person's most pressing
physical and mental-health needs. Prioritize by expected health benefit, and
make each task specific, measurable, and tailored to this individual — reflect
their age, sleep, activity level, stress, diet, habits, and any conditions —
rather than giving generic advice.

For each task provide:
- "taskName": a concise, actionable task title (a short string)
- "taskLength": the estimated time to complete it in whole hours (an integer, minimum 1)

Return ONLY a raw JSON array in EXACTLY this shape — no markdown, no code
fences, no comments, and no text before or after:
[{"taskName": "Example 1", "taskLength": 3}, {"taskName": "Example 2", "taskLength": 2}, {"taskName": "Example 3", "taskLength": 1}]
''';
      final content = [Content.text(prompt)];
      Map<String, dynamic> task = {};
      await model.generateContent(content).then((value) async {
        debugPrint(value.text.toString());
        // gemini-2.5-flash is a thinking model and often wraps the JSON in a
        // ```json ... ``` fence or surrounding prose; pull out the array so
        // jsonDecode doesn't throw on otherwise-valid output.
        final jsonString = _extractJsonArray(value.text);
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

  bool isListening() {
    emit(ChatBotListening());
    return _speechToText.isListening;
  }

  /// This has to happen only once per app
  void initSpeech() async {
    await _speechToText.initialize();
  }

  /// Each time to start a speech recognition session
  void startListening() async {
    await _speechToText.listen(onResult: _onSpeechResult);
  }

  /// Manually stop the active speech recognition session
  /// Note that there are also timeouts that each platform enforces
  /// and the SpeechToText plugin supports setting timeouts on the
  /// listen method.
  void stopListening() async {
    await _speechToText.stop();
  }

  /// This is the callback that the SpeechToText plugin calls when
  /// the platform returns recognized words.
  void _onSpeechResult(SpeechRecognitionResult result) {
    if (result.finalResult) {
      lastWords = result.recognizedWords;
      main(apiKey, result.recognizedWords);
    }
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
      final allergies = value.data()!['Allergies'];
      final avgHoursOfSleep = value.data()!['Avg. Hours of Sleep'];
      final diet = value.data()!['Diet'];
      final exerciseRoutine = value.data()!['Exercise Routine'];
      final familyHistory = value.data()!['Family History'];
      final gender = value.data()!['Gender'];
      final height = value.data()!['Height'];
      final medicalConditions = value.data()!['Medical Conditions'];
      final mentalHealthHistory = value.data()!['Mental Health History'];
      final physicalActivityHours = value.data()!['Physical Activity Hours'];
      final recreationalDrugUse = value.data()!['Recreational Drug Use'];
      final smokingHabits = value.data()!['Smoking Habits'];
      final stressManagement = value.data()!['Stress Management'];
      final weight = value.data()!['Weight'];
      final email = value.data()!['email'];
      // assessmentScore is the profile score's source of truth; fall back to
      // legacy healthScore for any not-yet-migrated doc.
      final healthScore =
          value.data()!['assessmentScore'] ?? value.data()!['healthScore'];
      final name = value.data()!['name'];
      userData.addAll({
        "age": "$age years",
        "alcoholConsumption": alcoholConsumption,
        "allergies": allergies,
        "avgHoursOfSleep": avgHoursOfSleep,
        "diet": diet,
        "exerciseRoutine": exerciseRoutine,
        "familyHistory": familyHistory,
        "gender": gender,
        "height": "$height cm",
        "medicalConditions": medicalConditions,
        "mentalHealthHistory": mentalHealthHistory,
        "physicalActivityHours": physicalActivityHours,
        "recreationalDrugUse": recreationalDrugUse,
        "smokingHabits": smokingHabits,
        "stressManagement": stressManagement,
        "weight": weight,
        "email": email,
        "healthScore": "$healthScore %",
        "name": name
      });
    });
    debugPrint(userData.toString());
  }
}
