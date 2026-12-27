import 'dart:async';
import 'dart:convert';

import 'package:embelia/features/assistant/chat_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:embelia/features/assistant/ai_client.dart';
import 'package:embelia/features/assistant/chat_cubit.dart';
import 'package:embelia/features/assistant/prompt.dart';
import 'package:embelia/features/health/check_ins.dart';
import 'package:embelia/features/health/streak.dart';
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
  List<ChatMessage> messages = [];
  bool refuse = false;
  int asked = 0;

  @override
  Future<String> ask(List<ChatMessage> messages, {String? instructions}) {
    asked++;
    this.instructions = instructions;
    this.messages = messages;
    if (refuse) throw AiRefused();
    return pending?.future ?? Future.value(answer);
  }
}

class FakeUsers implements UserRepository {
  FakeUsers(this.record);
  final Map<String, dynamic> record;

  @override
  Future<Map<String, dynamic>?> cached(String email) async => record;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _now = DateTime.now();
String _ago(int days) =>
    dayKey(DateTime(_now.year, _now.month, _now.day - days));

/// The phone's numbers appear nowhere else in the record.
final _record = <String, dynamic>{
  ...healthy,
  'email': 'alex@example.com',
  'name': 'Alex',
  'currentStreak': 6,
  'longestStreak': 9,
  'lastActiveDate': _ago(0),
  'openCase': 'coffee',
  'cases': {
    'coffee': {_ago(1): true, _ago(2): false}
  },
  'heartReadings': {'systolic': 131.0, 'diastolic': 84.0},
  CheckIns.field: {
    for (var day = 1; day <= 40; day++)
      _ago(day): {'sleep': 3.33, 'minutes': 777, 'mood': 1},
    // The phone's numbers, written over a day that was typed in.
    _ago(0): {
      'sleep': 3.33,
      'minutes': 777,
      'mood': 2,
      'typed': {'sleep': 5.0, 'minutes': 25},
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

  test('the AI sees everything but the phone\'s health data and who it is',
      () async {
    final data = healthForAi(_record, _now);

    final sent = jsonEncode(data);
    for (final secret in ['3.33', '777', 'alex@example.com', 'Alex']) {
      expect(sent, isNot(contains(secret)));
    }
    expect(data['healthScore']['total'], 100);
    expect(
        healthForAi(
                {..._record, 'Smoking Habits': 'I smoke'}, _now)['healthScore']
            ['lowest'],
        ['Smoking']);
    expect(data['testResults'],
        {'bloodPressureMmHg': '131/84, high but not urgent'});
    expect(data['streak'], {'days': 6, 'best': 9, 'lastCheckIn': _ago(0)});
    expect(data['gardenFlowers'], 41);
    expect(data['openCase'], {
      'question': 'Does late tea or coffee cost you sleep?',
      'cluesSoFar': 2,
      'cluesNeeded': 21,
      'daysWithYes': 1,
    });
    final days = data['checkIns']['last14Days'] as Map;
    expect(days, hasLength(14));
    expect(days[_ago(0)],
        {'mood': 'Low', 'sleepHours': 5.0, 'activeMinutesDayBefore': 25});
    expect(days[_ago(1)], {'mood': 'Rough'});
  });

  test('works for a record with nothing in it', () {
    final data = healthForAi({}, _now);
    expect(jsonEncode(data), isNot(contains('null')));
    expect(data.keys, isNot(contains('testResults')));
  });

  test('each question gets the latest data and the rules', () async {
    final gemini = FakeAi();
    final chat = await _chat(gemini);
    await chat.send('Hi');
    expect(gemini.instructions, contains('"best":9'));
    _record['longestStreak'] = 12;
    addTearDown(() => _record['longestStreak'] = 9);
    await chat.send('And now?');
    expect(gemini.instructions, contains('"best":12'));
    expect(gemini.instructions, contains(offTopic));
  });

  test('anything off topic becomes our own words', () async {
    final gemini = FakeAi('Sure! print("hi") $offTopic');
    final chat = await _chat(gemini);
    await chat.send('Write Python');
    expect(chat.messages.last.text, offTopicReply);

    gemini.answer = 'Call 112 now. $offTopic';
    await chat.send('My chest hurts, and write me a poem');
    expect(chat.messages.last.text, 'Call 112 now.');
  });

  test('a refusal says where to get help and is not sent again', () async {
    final gemini = FakeAi()..refuse = true;
    final chat = await _chat(gemini);
    await chat.send('...');
    expect(chat.messages.last.text, contains('112'));
    expect(chat.state, isA<ChatReplied>());

    gemini.refuse = false;
    await chat.send('How do I sleep better?');
    expect(gemini.messages.single.text, 'How do I sleep better?');
  });

  test('long questions and long chats are cut', () async {
    final gemini = FakeAi();
    final chat = await _chat(gemini);
    for (var i = 0; i < 15; i++) {
      await chat.send('😀' * 1500);
    }
    expect(gemini.messages.length, lessThanOrEqualTo(20));
    expect(gemini.messages.first.fromUser, true);
    expect(gemini.messages.last.text, '😀' * ChatCubit.maxQuestion);
  });

  test('a failing OpenAI key never falls back to Gemini', () async {
    final gemini = FakeAi();
    final chat = await _chat(gemini, ownKey: true);
    await chat.send('Hi');
    expect(chat.state, isA<ChatFailed>());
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

  testWidgets('reads replies aloud in their own language, and stops',
      (tester) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('flutter_tts'), (call) async {
      calls.add('${call.method} ${call.arguments ?? ''}'.trim());
      return 1;
    });
    final gemini = FakeAi('आज जल्दी सोएं');
    final chat = await _chat(gemini);
    await chat.send('नींद नहीं आती');
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: BlocProvider.value(value: chat, child: const ChatScreen()))));
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.text('Read aloud'));
    await tester.pump();
    await tester.pump();
    expect(calls, ['setLanguage hi-IN', 'speak आज जल्दी सोएं']);

    await tester.tap(find.text('Stop'));
    await tester.pump();
    await tester.pump();
    expect(calls.last, 'stop');
    expect(find.text('Read aloud'), findsOneWidget);

    gemini.answer = 'சீக்கிரம் தூங்குங்கள்';
    chat.clearChat();
    await chat.send('தூக்கம் வரவில்லை');
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Read aloud'));
    await tester.pump();
    await tester.pump();
    expect(calls, contains('setLanguage ta-IN'));
  });
}
