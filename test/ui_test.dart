import 'package:embelia/features/health/phone_health.dart';
import 'package:embelia/features/user/user_cubit.dart';
import 'package:embelia/features/assistant/chat_cubit.dart';
import 'package:embelia/app/router.dart';
import 'package:embelia/features/account/sign_in_screen.dart';
import 'package:embelia/features/assistant/chat_screen.dart';
import 'package:embelia/features/help/help_screen.dart';
import 'package:embelia/features/help/help_cubit.dart';
import 'package:embelia/features/assistant/open_ai_sheet.dart';
import 'package:embelia/features/account/delete_account_sheet.dart';
import 'package:embelia/features/home/home_view.dart';
import 'package:embelia/features/health/progress_sheet.dart';
import 'package:embelia/features/health/readings_sheet.dart';
import 'package:embelia/features/health/score_sheet.dart';
import 'package:embelia/features/account/settings_sheet.dart';
import 'package:embelia/features/user/questionnaire_screen.dart';
import 'package:embelia/features/tasks/add_task_sheet.dart';
import 'package:embelia/app/app_shell.dart';
import 'package:embelia/core/bloom.dart';
import 'package:embelia/features/health/check_ins.dart';
import 'package:embelia/features/help/faq_search.dart';
import 'package:embelia/features/health/health_score.dart';
import 'package:embelia/features/health/heart_score.dart';
import 'package:embelia/features/reminders/reminder_service.dart';
import 'package:embelia/features/tasks/score_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'check_ins_test.dart' show checkIns;
import 'health_score_test.dart' show healthy;
import 'heart_score_test.dart' show person;
import 'progress_test.dart' show month;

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

final _data = UserLoaded(
    health: HealthScore.from(healthy),
    streak: 6,
    longestStreak: 9,
    prizeMoney: 240,
    xp: 860);

UserLoaded _checkedIn(int days) => UserLoaded(
    health: HealthScore.from(healthy),
    checkIns: CheckIns.from(checkIns(DateTime.now(), [
      for (var i = 0; i < days; i++) (i.isEven ? 8 : 5, 30, i.isEven ? 5 : 2)
    ])),
    streak: 6,
    longestStreak: 9,
    prizeMoney: 240,
    xp: 860);

final _oldProfile = UserLoaded(
    health: null, streak: 6, longestStreak: 9, prizeMoney: 240, xp: 860);

Widget home(
        {UserLoaded? data,
        List<TaskRecord>? tasks,
        bool failed = false,
        Future<void> Function(String)? onComplete,
        CheckIn? measured,
        Future<void> Function(CheckIn, {required CheckIn typed})? onCheckIn}) =>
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
        onScore: () {},
        onCheckIn: onCheckIn ?? (_, {required typed}) async {},
        measured: measured,
        onConnectHealth: measured == null ? () {} : null,
        onSaveStreak: () {},
        onProgress: () {},
        onRemind: () {});

Widget signIn({void Function(String, String)? onSignIn, String? error}) =>
    SignInView(
        ready: true,
        busy: false,
        error: error,
        onSignIn: onSignIn ?? (_, __) {},
        onSignUp: (_, __, ___) {},
        onGoogle: () {},
        onApple: () {});

Widget chat(List<ChatMessage> messages, ChatState state,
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

const _measured = (sleep: 7.2, minutes: 34, mood: null);

Widget deleteForm(bool needsPassword,
        {Future<String?> Function(String?)? onDelete}) =>
    sheet(DeleteAccountForm(
        needsPassword: needsPassword,
        provider: 'Google',
        onDelete: onDelete ?? (_) async => null));

Widget score(Map<String, dynamic> answers) => sheet(ScoreView(
    score: HealthScore.from(answers)!,
    heart: HeartScore.from(answers),
    onUpdate: () {},
    onReadings: () {}));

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
  'home_first_check_in': () =>
      inShell(0, home(data: _checkedIn(1), tasks: _tasks)),
  'home_week': () => inShell(0, home(data: _checkedIn(20), tasks: _tasks)),
  'home_measured': () => inShell(
      0,
      home(
          data: UserLoaded(
              health: HealthScore.from(healthy),
              lostStreak: 6,
              streak: 0,
              longestStreak: 9,
              prizeMoney: 240,
              xp: 860),
          tasks: _tasks,
          measured: _measured)),
  'home_no_score': () => inShell(0, home(data: _oldProfile, tasks: _tasks)),
  'score': () => score({
        ...person,
        'Avg. Hours of Sleep': '5.5',
        'Weekly Activity Minutes': '60',
        'Smoking Habits': 'Quit under a year ago',
        'Weight': '90',
      }),
  'score_measured': () => score({
        ...person,
        HeartScore.field: {'systolic': 190, 'diastolic': 95},
      }),
  'score_too_young': () => score({...person, 'Age': '18'}),
  'readings': () =>
      sheet(ReadingsForm(initial: const {}, onSave: (_) async {})),
  'home_loading': () => inShell(0, home()),
  'home_failed': () => inShell(0, home(failed: true)),
  'home_empty': () => inShell(0, home(data: _data, tasks: const [])),
  'chat_empty': () => inShell(1, chat(const [], ChatIdle())),
  'chat': () => inShell(1, chat(_talk, ChatLoading())),
  'chat_error': () =>
      inShell(1, chat(_talk, ChatFailed("I couldn't reply just now."))),
  'chat_listening': () => inShell(1, chat(const [], ChatListening('I feel'))),
  'help': () => inShell(2, const HelpScreen()),
  'questions': () => HealthQuestionnaire(onFinish: (_) async {}),
  'add_task': () => sheet(AddTaskForm(onAdd: (_, __, ___) {})),
  'settings': () => sheet(SettingsView(
      name: 'Alex',
      email: 'alex@example.com',
      reminders: const {Reminder.water: true},
      signingOut: false,
      onReminder: (_, on) async => on,
      onSignOut: () {},
      phoneHealth: true,
      onPhoneHealth: (on) async => on,
      ownAi: false,
      onAssistant: () {},
      onDelete: () {})),
  'open_ai': () =>
      sheet(OpenAiForm(on: false, onSave: (_) async => null, onRemove: () {})),
  'open_ai_on': () =>
      sheet(OpenAiForm(on: true, onSave: (_) async => null, onRemove: () {})),
  'progress': () => sheet(ProgressView(answers: month())),
  'progress_first_day': () => sheet(ProgressView(answers: month(1))),
  'progress_empty': () => sheet(const ProgressView(answers: {})),
  'delete_account': () => deleteForm(true),
  'delete_google_account': () => deleteForm(false),
};

Widget app(Widget screen, {double text = 1}) => BlocProvider(
      create: (_) => HelpCubit(FaqSearch.instance),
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
    phone(tester, const Size(390, 1200));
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

  testWidgets('a check-in takes three taps and says when saving fails',
      (tester) async {
    phone(tester, const Size(390, 844));
    final saved = <CheckIn>[];
    await tester.pumpWidget(app(inShell(
        0,
        home(
            data: _data,
            tasks: _tasks,
            onCheckIn: (c, {required typed}) async {
              saved.add(c);
              throw 'offline';
            }))));
    for (final label in ['7', '30', 'Good']) {
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, label));
    }
    await settle(tester);
    expect(saved, [(sleep: 7.0, minutes: 30, mood: 4)]);
    expect(find.textContaining("couldn't save"), findsOneWidget);
    expect(find.text('How many hours did you sleep?'), findsOneWidget);
  });

  testWidgets('with Apple Health a check-in is one tap, or can be corrected',
      (tester) async {
    phone(tester, const Size(390, 844));
    final saved = <(CheckIn, CheckIn)>[];
    Future<void> open() => tester.pumpWidget(app(inShell(
        0,
        home(
            data: _data,
            tasks: _tasks,
            measured: _measured,
            onCheckIn: (c, {required typed}) async => saved.add((c, typed))))));
    await open();
    await settle(tester);
    expect(find.textContaining('7.2 hours of sleep'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Good'));
    await settle(tester);
    expect(saved.single, (
      (sleep: 7.2, minutes: 34, mood: 4),
      (sleep: null, minutes: null, mood: null)
    ));
    // The test's data never changes, so the card asks again.
    await tester.tap(find.text('Change'));
    for (final label in ['5', 'None', 'Low']) {
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, label));
    }
    await settle(tester);
    expect(saved.last, (
      (sleep: 5.0, minutes: 0, mood: 2),
      (sleep: 5.0, minutes: 0, mood: null)
    ));
  });

  testWidgets('deleting an account needs the password and shows errors',
      (tester) async {
    phone(tester, const Size(390, 844));
    final tried = <String?>[];
    await tester.pumpWidget(app(deleteForm(true, onDelete: (p) async {
      tried.add(p);
      return "That password isn't right.";
    })));
    final button = find.text('Delete my account');
    await tester.tap(button);
    await settle(tester);
    expect(tried, isEmpty);
    expect(find.text('Enter your password'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'secret12');
    await tester.tap(button);
    await settle(tester);
    expect(tried, ['secret12']);
    expect(find.text("That password isn't right."), findsOneWidget);
  });

  testWidgets("settings say so when the phone's health app can't connect",
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        theme: Bloom.theme,
        home: Scaffold(
            body: SettingsView(
                name: 'Alex',
                email: 'alex@example.com',
                reminders: const {},
                signingOut: false,
                onReminder: (_, on) async => on,
                onSignOut: () {},
                phoneHealth: false,
                onPhoneHealth: (_) async => false,
                ownAi: false,
                onAssistant: () {},
                onDelete: () {}))));
    await tester.tap(find.text(PhoneHealth.label));
    await tester.pumpAndSettle();
    expect(find.text(PhoneHealth.refused), findsOneWidget);
    expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile).first).value,
        false);
  });

  testWidgets('progress shows the touched day', (tester) async {
    phone(tester, const Size(390, 844));
    await tester.pumpWidget(app(sheet(ProgressView(answers: month()))));
    await settle(tester);
    expect(find.text('Today'), findsNWidgets(2)); // The day and the axis.
    final chart = tester.getRect(find
        .byWidgetPredicate((w) => w is CustomPaint && w.size.height == 170));
    await tester.tapAt(chart.centerLeft + const Offset(8, 0));
    await settle(tester);
    expect(find.text('Today'), findsOneWidget);
    await tester.tap(find.text('Mood'));
    await settle(tester);
    expect(find.textContaining('Mostly'), findsOneWidget);
  });

  testWidgets('rows keep their state when a task above them goes away', (
    tester,
  ) async {
    phone(tester, const Size(390, 1200));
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
          FilledButton,
          q.many
              ? 'None of these'
              : q.options.isEmpty
                  ? 'Next'
                  : q.options.first);
      await tester.ensureVisible(button);
      await tester.tap(button);
    }
    await settle(tester);
    expect(result!.keys, questions.map((q) => q.id));
    expect(result!['Age'], '25');
    expect(HealthScore.from(result!), isNotNull);
    expect(HeartScore.from(result!), isNotNull);
  });

  testWidgets('several conditions can be picked and unpicked', (tester) async {
    phone(tester, const Size(390, 844));
    Map<String, dynamic>? result;
    await tester.pumpWidget(app(HealthQuestionnaire(initial: const {
      HeartScore.conditionsField: ['Diabetes', 'Prediabetes']
    }, onFinish: (a) async => result = a)));
    for (final q in questions) {
      await settle(tester);
      if (q.many) {
        for (final o in ['Prediabetes', 'High cholesterol']) {
          await tester.ensureVisible(find.text(o));
          await tester.tap(find.text(o));
          await settle(tester);
        }
      }
      final button = find.widgetWithText(
          FilledButton, q.many || q.options.isEmpty ? 'Next' : q.options.first);
      await tester.ensureVisible(button);
      await tester.tap(button);
    }
    await settle(tester);
    expect(
        result![HeartScore.conditionsField], ['High cholesterol', 'Diabetes']);
  });

  testWidgets('chat sends trimmed text and ignores blanks', (tester) async {
    phone(tester, const Size(390, 844));
    final sent = <String>[];
    await tester.pumpWidget(
        app(inShell(1, chat(const [], ChatIdle(), onSend: sent.add))));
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
        onPressed: () =>
            showScoreSheet(context, person, onSaveReadings: (_) async {}),
        child: const Text('open'),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    // The phone's top padding is 47.
    expect(tester.getTopLeft(find.byType(BottomSheet)).dy,
        greaterThanOrEqualTo(47));
  });

  testWidgets('test results are checked, saved and shown in the score', (
    tester,
  ) async {
    phone(tester, const Size(390, 844));
    final saved = <Map<String, dynamic>>[];
    await tester.pumpWidget(app(Builder(
      builder: (context) => TextButton(
        onPressed: () => showScoreSheet(context, person,
            onSaveReadings: (r) async => saved.add(r)),
        child: const Text('open'),
      ),
    )));
    Future<void> press(String label) async {
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await press('open');
    expect(find.text('Estimate'), findsOneWidget);
    await press('Add my test results');
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '118');
    await press('Save');
    expect(find.text('Add both numbers'), findsOneWidget);
    await tester.enterText(fields.at(1), '76');
    await tester.enterText(fields.at(4), '56'); // Meant 5.6.
    await press('Save');
    expect(saved, isEmpty);
    await tester.enterText(fields.at(4), '5,6');
    await press('Save');
    expect(saved.single['systolic'], 118);
    expect(saved.single['hba1c'], 5.6);
    expect(find.text('Update my test results'), findsOneWidget);
    expect(
        find.textContaining('Your test results: blood pressure, blood sugar'),
        findsOneWidget);
  });

  test('the first screen is known before navigating', () async {
    Future<String> open(Future<bool> Function() check, {bool ready = false}) =>
        firstScreen(profileReady: ready, check: check);
    expect(await open(() async => true), Routes.home);
    expect(await open(() async => false), Routes.questionnaire);
    expect(await open(() async => throw 'offline'), Routes.home);
    // A finished profile opens home without asking the server.
    expect(
        await open(() => fail('should not check'), ready: true), Routes.home);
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
