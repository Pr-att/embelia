import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'package:embelia/features/account/auth_service.dart';
import 'package:embelia/core/local_storage.dart';
import 'package:embelia/features/assistant/ai_client.dart';

/// Something the user can act on, in words they can read.
class OpenAiException implements Exception {
  const OpenAiException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Answers with the user's own OpenAI key instead of the app's Gemini one. The
/// key stays in this phone's secure storage and is only ever sent to OpenAI.
class OpenAi implements AiClient {
  OpenAi(
    this._storage,
    this._auth, {
    http.Client? client,
    // Never moves to another phone with a backup.
    FlutterSecureStorage vault = const FlutterSecureStorage(
        iOptions: IOSOptions(
            accessibility: KeychainAccessibility.unlocked_this_device)),
  })  : _client = client,
        _vault = vault;

  static const model = 'gpt-6.2-sol';
  static const _name = 'openAiKey';

  /// Whose key it is. Kept outside the secure storage, which on an iPhone
  /// survives deleting the app. Nobody else may end up using this key.
  static const _owner = 'openAiOwner';

  final LocalStorage _storage;
  final AuthService _auth;
  final http.Client? _client;
  final FlutterSecureStorage _vault;

  bool get isOn {
    final owner = _storage.getString(_owner);
    return owner != null && owner == _auth.email;
  }

  /// Tries [key] with a tiny question. Throws an [OpenAiException] if OpenAI
  /// doesn't accept it.
  Future<void> check(String key) =>
      _send(key, const [ChatMessage('Reply with OK.', fromUser: true)]);

  Future<void> turnOn(String key) async {
    await _vault.write(key: _name, value: key);
    await _storage.setString(_owner, '${_auth.email}');
  }

  Future<void> turnOff() async {
    await _storage.remove(_owner);
    await _vault.delete(key: _name);
  }

  @override
  Future<String> ask(List<ChatMessage> messages, {String? instructions}) async {
    final key = await _vault.read(key: _name);
    // Checked after the read, in case the account changed meanwhile.
    if (key == null || !isOn) {
      throw const OpenAiException(
          'Your OpenAI key is missing. Add it again in settings.');
    }
    return _send(key, messages, instructions: instructions);
  }

  Future<String> _send(String key, List<ChatMessage> messages,
      {String? instructions}) async {
    final post = _client?.post ?? http.post;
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
            if (part['type'] == 'output_text')
              part['text']
            else if (part['type'] == 'refusal')
              throw AiRefused(),
    ].join();
  }
}
