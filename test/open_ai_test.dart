import 'dart:convert';

import 'package:embelia/core/local_storage.dart';
import 'package:embelia/features/account/auth_service.dart';
import 'package:embelia/features/assistant/ai_client.dart';
import 'package:embelia/features/assistant/open_ai.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeAuth implements AuthService {
  @override
  String? email = 'me@example.com';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// An [OpenAi] on a pretend phone that talks to [reply] instead of OpenAI.
Future<OpenAi> openAiWith(MockClientHandler reply, {AuthService? auth}) async {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  return OpenAi(
      LocalStorage(await SharedPreferences.getInstance()), auth ?? FakeAuth(),
      client: MockClient(reply));
}

Future<String> ask(MockClientHandler reply) async {
  final openAi = await openAiWith(reply);
  await openAi.turnOn('sk-test');
  return openAi.ask(const [
    ChatMessage('Hi', fromUser: true),
    ChatMessage('Hello', fromUser: false),
  ], instructions: 'Be kind');
}

void main() {
  test('sends the chat without letting OpenAI keep it, and skips reasoning',
      () async {
    late http.Request sent;
    final answer = await ask((request) async {
      sent = request;
      return http.Response.bytes(
          utf8.encode(jsonEncode({
            'output': [
              {'type': 'reasoning', 'summary': []},
              {
                'type': 'message',
                'content': [
                  {'type': 'output_text', 'text': 'Sleep well 🌼'}
                ]
              },
            ]
          })),
          200);
    });
    expect(answer, 'Sleep well 🌼');
    expect(sent.url.host, 'api.openai.com');
    expect(sent.headers['Authorization'], 'Bearer sk-test');
    final body = jsonDecode(sent.body) as Map;
    expect(body['store'], false);
    expect(body['instructions'], 'Be kind');
    expect(body['input'], [
      {'role': 'user', 'content': 'Hi'},
      {'role': 'assistant', 'content': 'Hello'},
    ]);
  });

  test('explains a refused key, no credit and no connection', () async {
    Matcher says(String text) => throwsA(isA<OpenAiException>()
        .having((e) => e.message, 'message', contains(text)));
    await expectLater(
        ask((_) async => http.Response('{}', 401)), says("didn't accept"));
    await expectLater(
        ask((_) async => http.Response('{}', 429)), says('credit'));
    await expectLater(ask((_) async => throw http.ClientException('offline')),
        says('connection'));
  });

  test('uses the key only for the person who added it', () async {
    final auth = FakeAuth();
    var requests = 0;
    final openAi = await openAiWith((_) async {
      requests++;
      return http.Response('{}', 200);
    }, auth: auth);
    await openAi.turnOn('sk-mine');
    expect(openAi.isOn, true);

    for (final other in ['someone@example.com', null]) {
      auth.email = other;
      expect(openAi.isOn, false);
      await expectLater(openAi.ask(const [ChatMessage('Hi', fromUser: true)]),
          throwsA(isA<OpenAiException>()));
    }
    expect(requests, 0);
  });
}
