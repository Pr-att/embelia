import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:http/http.dart' as http;

import 'package:embelia/features/assistant/ai_client.dart';

class Gemini implements AiClient {
  Gemini(this._apiKey, {http.Client? client}) : _client = client;
  final String _apiKey;
  final http.Client? _client;

  @override
  Future<String> ask(List<ChatMessage> messages, {String? instructions}) =>
      _ask(messages, instructions).timeout(answerWithin);

  Future<String> _ask(List<ChatMessage> messages, String? instructions) async {
    final model = GenerativeModel(
      model: 'gemini-3.5-flash-lite',
      apiKey: _apiKey,
      httpClient: _client,
      systemInstruction:
          instructions == null ? null : Content.system(instructions),
      // Steady rather than inventive.
      generationConfig: GenerationConfig(temperature: 0.3),
      safetySettings: [
        for (final c in [
          HarmCategory.harassment,
          HarmCategory.hateSpeech,
          HarmCategory.sexuallyExplicit,
        ])
          SafetySetting(c, HarmBlockThreshold.medium),
        // Looser, or it would turn away people who ask for help with self-harm.
        SafetySetting(HarmCategory.dangerousContent, HarmBlockThreshold.high),
      ],
    );
    final content = [
      for (final m in messages)
        m.fromUser ? Content.text(m.text) : Content.model([TextPart(m.text)]),
    ];
    GenerateContentResponse response;
    try {
      response = await model.generateContent(content);
    } on GenerativeAISdkException {
      // Now and then Gemini sends an empty message, which the package can't
      // read. Asking again helps. Otherwise it was blocked for a reason that is
      // newer than the package.
      try {
        response = await model.generateContent(content);
      } on GenerativeAISdkException {
        throw AiRefused();
      }
    }
    try {
      return response.text ?? '';
    } on GenerativeAIException {
      throw AiRefused(); // Blocked by the safety settings.
    }
  }
}
