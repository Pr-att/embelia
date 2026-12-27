import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../authentication/user_auth.dart';
import '../localStorage/local_storage.dart';

/// Something the user can act on, in words they can read.
class OpenAiException implements Exception {
  const OpenAiException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Answers with the user's own OpenAI key instead of the app's Gemini one. The
/// key stays in this phone's secure storage and is only ever sent to OpenAI.
class OpenAi {
  static const model = 'gpt-6.2-sol';
  // Never moves to another phone with a backup.
  static const _storage = FlutterSecureStorage(
      iOptions: IOSOptions(
          accessibility: KeychainAccessibility.unlocked_this_device));
  static const _name = 'openAiKey';

  /// Whose key it is. Kept outside the secure storage, which on an iPhone
  /// survives deleting the app. Nobody else may end up using this key.
  static const _owner = 'openAiOwner';

  static bool get isOn {
    final owner = LocalStorage.getString(_owner);
    return owner != null && owner == UserAuth().userEmail;
  }

  /// Tries [key] with a tiny question. Throws an [OpenAiException] if OpenAI
  /// doesn't accept it.
  static Future<void> check(String key) =>
      ask(const [(text: 'Reply with OK.', fromUser: true)], key: key);

  static Future<void> turnOn(String key) async {
    await _storage.write(key: _name, value: key);
    await LocalStorage.setString(_owner, '${UserAuth().userEmail}');
  }

  static Future<void> turnOff() async {
    await LocalStorage.remove(_owner);
    await _storage.delete(key: _name);
  }

  static Future<String> ask(List<({String text, bool fromUser})> messages,
      {String? instructions, String? key, http.Client? client}) async {
    key ??= await _storage.read(key: _name);
    if (key == null) {
      throw const OpenAiException(
          'Your OpenAI key is missing. Add it again in settings.');
    }
    final post = client?.post ?? http.post;
    final http.Response response;
    try {
      response = await post(
        Uri.https('api.openai.com', '/v1/responses'),
        headers: {
          'Authorization': 'Bearer $key',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': model,
          // Otherwise OpenAI keeps these health questions for 30 days.
          'store': false,
          if (instructions != null) 'instructions': instructions,
          'input': [
            for (final m in messages)
              {'role': m.fromUser ? 'user' : 'assistant', 'content': m.text},
          ],
        }),
      ).timeout(const Duration(seconds: 60));
    } catch (_) {
      throw const OpenAiException(
          "We couldn't reach OpenAI. Check your connection.");
    }
    if (response.statusCode != 200) {
      throw OpenAiException(switch (response.statusCode) {
        401 => "OpenAI didn't accept your key. Check it in settings.",
        403 || 404 => "Your OpenAI key can't use $model.",
        429 => 'Your OpenAI account is out of credit or over its limit.',
        _ => "OpenAI couldn't answer just now. Try again in a moment.",
      });
    }
    // The answer can sit behind other items, such as the model's reasoning.
    final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
    return [
      for (final item in body['output'] as List? ?? const [])
        if (item['type'] == 'message')
          for (final part in item['content'] as List)
            if (part['type'] == 'output_text') part['text'],
    ].join();
  }
}
