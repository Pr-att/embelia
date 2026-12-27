import 'dart:async';
import 'dart:convert';

import 'package:embelia/features/assistant/ai_client.dart';
import 'package:embelia/features/assistant/gemini.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  Future<String> ask(List<Object> replies) {
    final left = [...replies];
    return Gemini('key',
            client: MockClient(
                (_) async => http.Response(jsonEncode(left.removeAt(0)), 200)))
        .ask(const [ChatMessage('Hi', fromUser: true)], instructions: 'Rules');
  }

  const empty = {
    'candidates': [
      {'content': <String, Object>{}, 'finishReason': 'STOP'}
    ]
  };
  const hello = {
    'candidates': [
      {
        'content': {
          'role': 'model',
          'parts': [
            {'text': 'Hello'}
          ]
        }
      }
    ]
  };

  test('asks once more after an empty message', () async {
    expect(await ask([empty, hello]), 'Hello');
  });

  testWidgets('gives up when the connection hangs', (tester) async {
    Object? error;
    final hangs = MockClient((_) => Completer<http.Response>().future);
    unawaited(Gemini('key', client: hangs)
        .ask(const [ChatMessage('Hi', fromUser: true)]).then((_) {},
            onError: (Object e) => error = e));
    await tester.pump(answerWithin);
    expect(error, isA<TimeoutException>());
  });

  test('says so when the question is blocked, for old and new reasons',
      () async {
    const safety = {
      'promptFeedback': {'blockReason': 'SAFETY', 'safetyRatings': <Object>[]}
    };
    const newer = {
      'promptFeedback': {'blockReason': 'PROHIBITED_CONTENT'}
    };
    expect(ask([safety]), throwsA(isA<AiRefused>()));
    expect(ask([newer, newer]), throwsA(isA<AiRefused>()));
  });
}
