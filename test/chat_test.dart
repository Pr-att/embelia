import 'dart:async';
import 'dart:convert';

import 'package:embelia/features/assistant/ai_client.dart';
import 'package:embelia/features/assistant/chat_cubit.dart';
import 'package:embelia/features/health/check_ins.dart';
import 'package:embelia/features/user/user_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'health_score_test.dart' show healthy;
import 'open_ai_test.dart' show FakeAuth, openAiWith;

class FakeAi implements AiClient {
  FakeAi([this.answer = 'Hello']);
  String answer;
  Completer<String>? pending;
  String? instructions;
  int asked = 0;

  @override
  Future<String> ask(List<ChatMessage> messages, {String? instructions}) {
    asked++;
    this.instructions = instructions;
    return pending?.future ?? Future.value(answer);
  }
}

class FakeUsers implements UserRepository {
  FakeUsers(this.record);
  final Map<String, dynamic> record;

  @override
  Future<Map<String, dynamic>?> load(String email) async => record;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Values that appear nowhere else in the record.
final _record = <String, dynamic>{
  ...healthy,
  CheckIns.field: {
    for (var day = 1; day <= 28; day++)
      '2026-12-${'$day'.padLeft(2, '0')}': {
        'sleep': 3.33,
        'minutes': 777,
        'mood': 1
      },
  },
};

Future<ChatCubit> _chat(FakeAi gemini, {bool ownKey = false}) async {
  final openAi = await openAiWith((_) async => http.Response('{}', 401));
  if (ownKey) await openAi.turnOn('sk-test');
  return ChatCubit(
      gemini: gemini,
      openAi: openAi,
      users: FakeUsers(_record),
      auth: FakeAuth());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('check-ins never reach the AI', () async {
    final without = {..._record}..remove(CheckIns.field);
    expect(healthForAi(_record), healthForAi(without));
    final sent = jsonEncode(healthForAi(_record));
    for (final secret in [CheckIns.field, '2026-12-', '3.33', '777', 'mood']) {
      expect(sent, isNot(contains(secret)));
    }

    final gemini = FakeAi();
    final chat = await _chat(gemini);
    await chat.loadHealthProfile();
    await chat.send('Hi');
    expect(gemini.instructions, contains('${healthForAi(_record)}'));
    expect(gemini.instructions, isNot(contains('777')));
  });

  test('a failing OpenAI key never falls back to Gemini', () async {
    final gemini = FakeAi();
    final chat = await _chat(gemini, ownKey: true);
    await chat.send('Hi');
    expect(chat.state, isA<ChatFailed>());
    expect(await chat.suggestTasks(), isEmpty);
    expect(gemini.asked, 0);
  });

  test('drops a reply that arrives after the chat was cleared', () async {
    final gemini = FakeAi()..pending = Completer();
    final chat = await _chat(gemini);
    final sending = chat.send('Hi');
    chat.clearChat();
    gemini.pending!.complete('Too late');
    await sending;
    expect(chat.messages, isEmpty);
    expect(chat.state, isA<ChatIdle>());
  });

  test('reads task suggestions out of whatever the AI wraps them in', () async {
    final gemini = FakeAi('Here you go:\n```json\n'
        '[{"taskName": "Walk for 10 minutes", "taskLength": 3},'
        ' {"taskName": "  "}, {"taskName": null}, "junk", 4,'
        ' {"taskName": "Drink water", "taskLength": "soon"}]\n```');
    final chat = await _chat(gemini);
    expect(await chat.suggestTasks(), [
      (name: 'Walk for 10 minutes', hours: 3.0),
      (name: 'Drink water', hours: 1.0),
    ]);
    for (final rubbish in ['', 'no idea', '] [', '[not json]']) {
      gemini.answer = rubbish;
      expect(await chat.suggestTasks(), isEmpty, reason: rubbish);
    }
  });
}
