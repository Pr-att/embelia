import 'dart:convert';

import 'package:embelia/geminiAI/open_ai.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Future<String> ask(MockClientHandler reply) => OpenAi.ask(
    const [(text: 'Hi', fromUser: true), (text: 'Hello', fromUser: false)],
    instructions: 'Be kind', key: 'sk-test', client: MockClient(reply));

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
}
