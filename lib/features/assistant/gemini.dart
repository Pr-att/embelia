import 'package:google_generative_ai/google_generative_ai.dart';

import 'package:embelia/features/assistant/ai_client.dart';

class Gemini implements AiClient {
  Gemini(this._apiKey);
  final String _apiKey;

  @override
  Future<String> ask(List<ChatMessage> messages, {String? instructions}) async {
    final model = GenerativeModel(
      model: 'gemini-2.5-flash',
      apiKey: _apiKey,
      systemInstruction:
          instructions == null ? null : Content.system(instructions),
    );
    final response = await model.generateContent([
      for (final m in messages)
        m.fromUser ? Content.text(m.text) : Content.model([TextPart(m.text)]),
    ]);
    return response.text ?? '';
  }
}
