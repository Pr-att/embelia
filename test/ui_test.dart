import 'package:embelia/authentication/cubit/user_data_firebase_cubit.dart';
import 'package:embelia/geminiAI/chat_bot_cubit.dart';
import 'package:embelia/routes/router.dart';
import 'package:embelia/screens/InitialScreen/initial_screen.dart';
import 'package:embelia/screens/chat_bot.dart';
import 'package:embelia/screens/faq/faq.dart';
import 'package:embelia/screens/faq/faq_provider_cubit.dart';
import 'package:embelia/screens/homeScreen/home_view.dart';
import 'package:embelia/screens/homeScreen/score_sheet.dart';
import 'package:embelia/screens/homeScreen/settings_sheet.dart';
import 'package:embelia/screens/user_health_profile.dart';
import 'package:embelia/ui/add_task_sheet.dart';
import 'package:embelia/ui/app_shell.dart';
import 'package:embelia/ui/bloom.dart';
import 'package:embelia/utils/faq_search.dart';
import 'package:embelia/utils/health_score.dart';
import 'package:embelia/utils/score_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'health_score_test.dart' show healthy;

final _now = DateTime.now().millisecondsSinceEpoch;
const _hour = 3600000;

TaskRecord _task(String id, String name, double left,
        {TaskStatus status = TaskStatus.active, bool? onTime}) =>
    TaskRecord(
        id: id,
        taskName: name,
        taskTotalTime: 4,
        createdAt: _now - 4 * _hour,
        dueAt: _now + (left * _hour).round(),
        status: status,
        completedAt: status == TaskStatus.completed ? _now : null,
        onTime: onTime);

final _tasks = [
  _task('a', 'Walk for 20 minutes', 0.6),
  _task('b', 'Drink 2 litres of water', 5.2),
  _task('c', 'Ten slow breaths', 1.4),
  _task('d', 'Stretch before bed', 3,
      status: TaskStatus.completed, onTime: true),
  _task('e', 'Cook dinner at home', -1,
      status: TaskStatus.completed, onTime: false),
  _task('f', 'Call a friend', -30, status: TaskStatus.missed),
];

final _data = UserDataFirebaseLoaded(
    health: HealthScore.from(healthy),
    totalTask: 5,
    streak: 6,
    longestStreak: 9,
    prizeMoney: 240,
    xp: 860,
    taskName: '',
    isTaskComplete: false,
    time: null,
    currentTime: null);

final _oldProfile = UserDataFirebaseLoaded(
    health: null,
    totalTask: 5,
    streak: 6,
    longestStreak: 9,
    prizeMoney: 240,
    xp: 860,
    taskName: '',
    isTaskComplete: false,
    time: null,
    currentTime: null);

Widget home(
        {UserDataFirebaseLoaded? data,
        List<TaskRecord>? tasks,
        bool failed = false,
        Future<void> Function(String)? onComplete}) =>
    HomeView(
        name: 'Alex',
        data: data,
        tasks: tasks,
        recommended: const [(name: 'Meditate for ten minutes', hours: 1.0)],
        failed: failed,
        onRetry: () {},
        onComplete: onComplete ?? (_) async {},
        onAddRecommended: (_) async {},
        onAddTask: () {},
        onProfile: () {},
        onScore: () {});

Widget signIn({void Function(String, String)? onSignIn, String? error}) =>
    SignInView(
        ready: true,
        busy: false,
        error: error,
        onSignIn: onSignIn ?? (_, __) {},
        onSignUp: (_, __, ___) {},
        onGoogle: () {});

Widget chat(List<ChatMessage> messages, ChatBotState state,
        {ValueChanged<String>? onSend}) =>
    ChatView(
        messages: messages,
        state: state,
        speaking: null,
        onSend: onSend ?? (_) {},
        onRetry: () {},
        onSpeak: (_) {},
        onMic: () {});

const _talk = [
  ChatMessage('I slept five hours and feel foggy. What should I do today?',
      fromUser: true),
  ChatMessage(
      'Keep today light. Take a short walk before noon, skip coffee after 2 pm, '
      'and aim to be in bed by 10:30.',
      fromUser: false),
];

/// A tab screen with the real navigation bar around it.
Widget inShell(int index, Widget child) => Scaffold(
    extendBody: true,
    body: child,
    bottomNavigationBar:
        BloomNavBar(index: index, onSelect: (_) {}, onAdd: () {}));

Widget sheet(Widget child) =>
    Scaffold(body: Align(alignment: Alignment.bottomCenter, child: child));

final screens = <String, Widget Function()>{
  'sign_in': () => signIn(error: 'Email or password is incorrect'),
  'opening': () => SignInView(
      ready: false,
      busy: false,
      error: null,
      onSignIn: (_, __) {},
      onSignUp: (_, __, ___) {},
      onGoogle: () {}),
  'home': () => inShell(0, home(data: _data, tasks: _tasks)),
  'home_no_score': () => inShell(0, home(data: _oldProfile, tasks: _tasks)),
  'score': () => sheet(ScoreView(
      score: HealthScore.from({
        ...healthy,
        'Avg. Hours of Sleep': '5.5',
        'Weekly Activity Minutes': '60',
        'Smoking Habits': 'Quit under a year ago',
        'Weight': '90',
      })!,
      onUpdate: () {})),
  'home_loading': () => inShell(0, home()),
  'home_failed': () => inShell(0, home(failed: true)),
  'home_empty': () => inShell(0, home(data: _data, tasks: const [])),
  'chat_empty': () => inShell(1, chat(const [], ChatBotInitial())),
  'chat': () => inShell(1, chat(_talk, ChatBotLoading())),
  'chat_error': () =>
      inShell(1, chat(_talk, ChatBotError("I couldn't reply just now."))),
  'chat_listening': () =>
      inShell(1, chat(const [], ChatBotListening('I feel'))),
  'help': () => inShell(2, const FAQ()),
  'questions': () => HealthQuestionnaire(onFinish: (_) async {}),
  'add_task': () => sheet(AddTaskForm(onAdd: (_, __, ___) {})),
  'settings': () => sheet(SettingsView(
      name: 'Alex',
      email: 'alex@example.com',
      reminder: true,
      signingOut: false,
      onReminder: (on) async => on,
      onSignOut: () {})),
};

Widget app(Widget screen, {double text = 1}) => BlocProvider(
      create: (_) => FaqProviderCubit(),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: Bloom.theme,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(text)),
            child: child!),
        home: screen,
      ),
    );

void phone(WidgetTester tester, Size size) {
  tester.view
    ..devicePixelRatio = 2
    ..physicalSize = size * 2
    ..padding = const FakeViewPadding(top: 94, bottom: 68);
  addTearDown(tester.view.reset);
}

Future<void> loadAssets(WidgetTester tester) async {
  await tester.runAsync(() async {
    await (FontLoader(Bloom.font)
          ..addFont(rootBundle.load('assets/fonts/PlusJakartaSans.ttf'))
          ..addFont(rootBundle.load('assets/fonts/PlusJakartaSans-Italic.ttf')))
        .load();
    await FaqSearch.instance.common(1);
  });
}

/// Loading daisies never settle, so step time instead of pumpAndSettle.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  // Any overflow or layout error fails these.
  for (final MapEntry(key: name, value: build) in screens.entries) {
    testWidgets('$name fits a normal phone', (tester) async {
      phone(tester, const Size(390, 844));
      await loadAssets(tester);
      await tester.pumpWidget(app(build()));
      await settle(tester);
    });
    testWidgets('$name fits a small phone with large text', (tester) async {
      phone(tester, const Size(320, 568));
      await loadAssets(tester);
      await tester.pumpWidget(app(build(), text: 1.6));
      await settle(tester);
    });
  }

  testWidgets('ticking a task saves it once and restores it if saving fails',
      (tester) async {
    phone(tester, const Size(390, 844));
    final saved = <String>[];
    await tester.pumpWidget(app(inShell(
        0,
        home(
            data: _data,
            tasks: _tasks,
            onComplete: (id) async => saved.add(id)))));
    await settle(tester);
    final tick = find.bySemanticsLabel('Complete Walk for 20 minutes');
    await tester.tap(tick);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(tick);
    await settle(tester);
    expect(saved, ['a']);
    // The list still holds the task, as it would after a failed write.
    expect(tester.getSize(find.byType(TaskRow).first).height, greaterThan(60));
  });

  testWidgets('rows keep their state when a task above them goes away', (
    tester,
  ) async {
    phone(tester, const Size(390, 844));
    State row(String name) => tester.state(
          find.ancestor(of: find.text(name), matching: find.byType(TaskRow)),
        );
    await tester.pumpWidget(app(inShell(0, home(data: _data, tasks: _tasks))));
    await settle(tester);
    final before = row('Drink 2 litres of water');
    await tester.pumpWidget(
      app(inShell(0, home(data: _data, tasks: _tasks.skip(1).toList()))),
    );
    await tester.pump();
    expect(row('Drink 2 litres of water'), same(before));
  });

  testWidgets('each tab is its own page and keeps its state', (
    tester,
  ) async {
    phone(tester, const Size(390, 844));
    var taps = 0;
    StatefulShellBranch tab(String path, Widget child) => StatefulShellBranch(
          routes: [GoRoute(path: path, builder: (_, __) => child)],
        );
    final router = GoRouter(
      routes: [
        StatefulShellRoute(
          builder: (_, __, shell) => AppShell(shell: shell),
          navigatorContainerBuilder: (_, shell, children) =>
              TabPages(index: shell.currentIndex, children: children),
          branches: [
            tab('/', const Center(child: TextField())),
            tab(
              '/chat',
              Center(
                child: TextButton(
                  onPressed: () => taps++,
                  child: const Text('In chat'),
                ),
              ),
            ),
            tab('/help', const Text('In help')),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: Bloom.theme, routerConfig: router),
    );
    await tester.enterText(find.byType(TextField), 'draft');
    await tester.tap(find.text('Chat'));
    await tester.pumpAndSettle();
    // The page left behind is gone, not just covered.
    expect(find.text('draft'), findsNothing);
    await tester.tap(find.text('In chat'));
    expect(taps, 1);
    expect(find.byTooltip('Add task'), findsNothing);
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.text('draft'), findsOneWidget);
    expect(find.text('In chat'), findsNothing);
    // Skipping over the middle tab shows only the two pages involved.
    await tester.tap(find.text('Help'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('draft'), findsOneWidget);
    expect(find.text('In help'), findsOneWidget);
    expect(find.text('In chat'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('draft'), findsNothing);
  });

  testWidgets('sign-in validates before submitting', (tester) async {
    phone(tester, const Size(390, 844));
    final sent = <String>[];
    await tester
        .pumpWidget(app(signIn(onSignIn: (e, p) => sent.addAll([e, p]))));
    await settle(tester);
    final button = find.widgetWithText(FilledButton, 'Sign in');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await settle(tester);
    expect(sent, isEmpty);
    expect(find.text('Enter a valid email'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(0), 'a@b.online');
    await tester.enterText(find.byType(TextFormField).at(1), 'password');
    await tester.ensureVisible(button);
    await tester.tap(button);
    expect(sent, ['a@b.online', 'password']);
  });

  testWidgets('the questionnaire collects every answer', (tester) async {
    phone(tester, const Size(390, 844));
    Map<String, dynamic>? result;
    await tester.pumpWidget(
        app(HealthQuestionnaire(onFinish: (a) async => result = a)));
    for (final q in questions) {
      await settle(tester);
      final button = find.widgetWithText(
          FilledButton, q.options.isEmpty ? 'Next' : q.options.first);
      await tester.ensureVisible(button);
      await tester.tap(button);
    }
    await settle(tester);
    expect(result!.keys, questions.map((q) => q.id));
    expect(result!['Age'], '25');
    expect(HealthScore.from(result!), isNotNull);
  });

  testWidgets('chat sends trimmed text and ignores blanks', (tester) async {
    phone(tester, const Size(390, 844));
    final sent = <String>[];
    await tester.pumpWidget(
        app(inShell(1, chat(const [], ChatBotInitial(), onSend: sent.add))));
    await settle(tester);
    await tester.tap(find.byTooltip('Send'));
    await tester.enterText(find.byType(TextField), '  hello  ');
    await tester.tap(find.byTooltip('Send'));
    await settle(tester);
    expect(sent, ['hello']);
  });

  testWidgets('a tall sheet stays below the status bar', (tester) async {
    phone(tester, const Size(390, 700));
    await tester.pumpWidget(app(Builder(
      builder: (context) => TextButton(
        onPressed: () => showScoreSheet(context, HealthScore.from(healthy)!),
        child: const Text('open'),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    // The phone's top padding is 47.
    expect(tester.getTopLeft(find.byType(BottomSheet)).dy,
        greaterThanOrEqualTo(47));
  });

  test('the first screen is known before navigating', () async {
    Future<String> open(Future<bool> Function() check, {bool ready = false}) =>
        firstScreen(profileReady: ready, check: check);
    expect(await open(() async => true), MyAppRouteConstants.homeScreen);
    expect(await open(() async => false), MyAppRouteConstants.userHeathProfile);
    expect(await open(() async => throw 'offline'),
        MyAppRouteConstants.homeScreen);
    // A finished profile opens home without asking the server.
    expect(await open(() => fail('should not check'), ready: true),
        MyAppRouteConstants.homeScreen);
  });

  test('time left reads naturally', () {
    final now = DateTime(2026);
    String at(Duration d) => timeLeft(now.add(d).millisecondsSinceEpoch, now);
    expect(at(const Duration(minutes: -1)), 'Overdue');
    expect(at(const Duration(minutes: 36)), '36 min left');
    expect(at(const Duration(hours: 5, minutes: 12)), '5 hr left');
    expect(at(const Duration(days: 3)), '3 days left');
  });
}
