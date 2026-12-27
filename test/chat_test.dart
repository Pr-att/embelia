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
import 'package:embelia/features/tasks/score_engine.dart';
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

  final list = <TaskRecord>[];

  @override
  Future<Map<String, dynamic>?> cached(String email) async => record;
  @override
  Stream<List<TaskRecord>> tasks(String email) => Stream.value(list);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _now = DateTime.now();
String _ago(int days) => ScoreEngine.localDateString(
    DateTime(_now.year, _now.month, _now.day - days));

/// The phone's numbers appear nowhere else in the record.
final _record = <String, dynamic>{
  ...healthy,
  'email': 'alex@example.com',
  'name': 'Alex',
  'currentStreak': 6,
  'longestStreak': 9,
  'lastActiveDate': _ago(0),
  'xp': 60,
  'prizeMoney': 41,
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
    final ms = _now.millisecondsSinceEpoch;
    TaskRecord task(String name, TaskStatus status, int day) => TaskRecord(
        taskName: name,
        taskTotalTime: 1,
        createdAt: ms,
        dueAt: ms - day * 86400000 + 7200000,
        status: status,
        completedAt: status == TaskStatus.completed ? ms : null,
        onTime: status == TaskStatus.completed ? true : null);
    final data = healthForAi(
        _record,
        [
          task('Walk', TaskStatus.active, 0),
          task('Stretch', TaskStatus.completed, 0),
          task('Read', TaskStatus.active, 5),
          task('Swim', TaskStatus.missed, 50),
        ],
        _now);

    final sent = jsonEncode(data);
    for (final secret in ['3.33', '777', 'alex@example.com', 'Alex']) {
      expect(sent, isNot(contains(secret)));
    }
    expect(data['healthScore']['total'], 100);
    expect(
        healthForAi({..._record, 'Smoking Habits': 'I smoke'}, [], _now)[
            'healthScore']['lowest'],
        ['Smoking']);
    expect(data['tasks']['latestMissed'], [startsWith('Read, ')]);
    expect(data['tasks']['latestCompleted'], [startsWith('Stretch, ')]);
    expect(data['testResults'],
        {'bloodPressureMmHg': '131/84, high but not urgent'});
    expect(data['effort'], containsPair('streakDays', 6));
    expect(data['effort'], containsPair('todayCounts', true));
    expect(data['effort'], containsPair('xpToNextLevel', 140));
    expect(data['tasks']['open'], [
      {'name': 'Walk', 'hoursLeft': 2}
    ]);
    expect(
        data['tasks']['last30Days'], {'done': 1, 'doneOnTime': 1, 'missed': 1});
    final days = data['checkIns']['last14Days'] as Map;
    expect(days, hasLength(14));
    expect(days[_ago(0)],
        {'mood': 'Low', 'sleepHours': 5.0, 'activeMinutesDayBefore': 25});
    expect(days[_ago(1)], {'mood': 'Rough'});
  });

  test('works for a record with nothing in it', () {
    final data = healthForAi({}, [], _now);
    expect(jsonEncode(data), isNot(contains('null')));
    expect(data.keys, isNot(contains('testResults')));
  });

  test('each question gets the latest data and the rules', () async {
    final gemini = FakeAi();
    final chat = await _chat(gemini);
    await chat.send('Hi');
    expect(gemini.instructions, contains('"coins":41'));
    _record['prizeMoney'] = 51;
    addTearDown(() => _record['prizeMoney'] = 41);
    await chat.send('And now?');
    expect(gemini.instructions, contains('"coins":51'));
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

  test('tasks for someone who signed out meanwhile are dropped', () async {
    final gemini = FakeAi()..pending = Completer();
    final chat = await _chat(gemini);
    final tasks = chat.suggestTasks();
    chat.clearChat();
    gemini.pending!.complete('[{"taskName": "Walk", "taskLength": 1}]');
    expect(await tasks, isEmpty);
  });

  test('reads task suggestions out of whatever the AI wraps them in', () async {
    final gemini = FakeAi('Here you go:\n```json\n'
        '[{"taskName": "Walk for 10 minutes", "taskLength": 3},'
        ' {"taskName": "  "}, {"taskName": null}, "junk", 4,'
        ' {"taskName": "Drink water", "taskLength": "soon"},'
        ' {"taskName": "${'long ' * 20}"},'
        ' {"taskName": "Rest", "taskLength": 900},'
        ' {"taskName": "One too many"}]\n```');
    final chat = await _chat(gemini);
    expect(await chat.suggestTasks(), [
      (name: 'Walk for 10 minutes', hours: 3.0),
      (name: 'Drink water', hours: 1.0),
      (name: 'Rest', hours: 12.0),
    ]);
    for (final rubbish in ['', 'no idea', '] [', '[not json]']) {
      gemini.answer = rubbish;
      expect(await chat.suggestTasks(), isEmpty, reason: rubbish);
    }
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
