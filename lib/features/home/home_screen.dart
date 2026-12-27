import 'dart:async';

import 'package:embelia/features/user/user_cubit.dart';
import 'package:embelia/features/user/user_repository.dart';
import 'package:embelia/features/assistant/chat_cubit.dart';
import 'package:embelia/app/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:embelia/features/account/auth_service.dart';
import 'package:embelia/features/tasks/add_task_sheet.dart';
import 'package:embelia/features/health/phone_health.dart';
import 'package:embelia/features/health/check_ins.dart';
import 'package:embelia/core/logger.dart';
import 'package:embelia/features/reminders/reminder_service.dart';
import 'package:embelia/features/tasks/score_engine.dart';
import 'package:embelia/features/home/home_view.dart';
import 'package:embelia/features/health/progress_sheet.dart';
import 'package:embelia/features/health/score_sheet.dart';
import 'package:embelia/features/account/settings_sheet.dart';

/// Loads the signed-in user's data and hands it to [HomeView].
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final _cubit = context.read<UserCubit>();
  late final _auth = context.read<AuthService>();
  late final _users = context.read<UserRepository>();
  late final _phone = context.read<PhoneHealth>();
  late final _reminders = context.read<ReminderService>();
  final _subs = <StreamSubscription<Object?>>[];
  Timer? _minute;

  /// Null until loaded. Kept across the cubit's loading states so the screen
  /// updates in place instead of flashing a spinner.
  UserLoaded? _data;
  List<TaskRecord>? _tasks;
  List<Recommendation>? _recommended;
  bool _failed = false;

  /// The score or the questionnaire is about to open.
  bool _opening = false;

  /// Today, according to the phone's health app.
  CheckIn? _measured;
  AppLifecycleListener? _resume;

  @override
  void initState() {
    super.initState();
    // Every read/write here needs a live Firebase session (the Firestore rules
    // require request.auth != null). If the session is gone, the email falls
    // back to a stored one and every read would be denied, so go to sign-in.
    if (!_auth.hasSession) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.goNamed(Routes.signIn);
      });
      return;
    }
    _reminders
        .start()
        .catchError((Object e) => logger.e('Reminders failed: $e'));
    _load();
    // The night's sleep is usually in by the time the app is opened again.
    _resume = AppLifecycleListener(onResume: _readHealth);
    // Keeps the "min left" labels honest, and starts the new day (missed tasks,
    // lapsed streak, fresh tasks) if the app stays open past midnight.
    var day = DateTime.now().day;
    _minute = Timer.periodic(const Duration(minutes: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (day == DateTime.now().day) return;
      day = DateTime.now().day;
      _load();
    });
  }

  Future<void> _load() async {
    final chat = context.read<ChatCubit>();
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    setState(() => _failed = false);

    try {
      _subs
        ..add(_users
            .tasks(_auth.email!)
            .listen((t) => setState(() => _tasks = t), onError: _fail))
        ..add(_users.recommendedTasks().listen(
          (r) => setState(() => _recommended = r),
          onError: (Object e) {
            logger.e('recommendedTasks failed: $e');
            setState(() => _recommended = const []);
          },
        ));

      await _cubit.init();
      if (!mounted) return;
      await _auth.setProfileReady(_cubit.profileCreated);
      if (!mounted) return;
      if (!_cubit.profileCreated) {
        context.goNamed(Routes.questionnaire);
        return;
      }
      await _auth.rememberName(_cubit.answers['name']);
      if (!mounted) return;
      setState(() {});
      _readHealth();
      await _addStarterTasks(_cubit, chat);
    } catch (e) {
      _fail(e);
    }
  }

  Future<void> _readHealth() async {
    if (!_phone.isOn) return setState(() => _measured = null);
    try {
      final now = DateTime.now();
      final week = await _phone.week(now);
      if (!mounted) return;
      setState(() => _measured = week[ScoreEngine.localDateString(now)]);
      // Only once the user's record is in, or it would look empty.
      if (_data != null) await _cubit.fillCheckIns(week);
    } catch (e) {
      logger.e('Filling in from ${PhoneHealth.label} failed: $e');
    }
  }

  void _fail(Object e) {
    logger.e('Home failed to load: $e');
    if (mounted) setState(() => _failed = true);
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _minute?.cancel();
    _resume?.dispose();
    super.dispose();
  }

  void _onUserData(BuildContext context, UserState state) {
    if (state is! UserLoaded) return;
    setState(() => _data = state);
    if (!state.justCompleted) return;
    final level = state.leveledUpTo;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content:
            Text(level != null ? 'You reached level $level' : 'Task completed'),
        persist: false,
        action:
            SnackBarAction(label: 'Undo', onPressed: _cubit.undoCompleteTask),
      ));
  }

  @override
  Widget build(BuildContext context) => BlocListener<UserCubit, UserState>(
        listener: _onUserData,
        child: HomeView(
          name: _auth.displayName,
          data: _data,
          tasks: _tasks,
          recommended: _recommended,
          failed: _failed && (_data == null || _tasks == null),
          onRetry: _load,
          onComplete: _cubit.completeTask,
          onAddRecommended: (r) => _cubit.addTask(r.name, r.hours),
          onAddTask: () => showAddTaskSheet(context),
          onProfile: () => showSettingsSheet(context).then((_) {
            // The phone's health app may have been switched there.
            if (mounted) _readHealth();
          }),
          opening: _opening,
          onScore: () async {
            // Both forms send every answer back, so they must not start from
            // an old copy.
            if (_opening) return;
            setState(() => _opening = true);
            await _cubit.fresh;
            if (!context.mounted) return;
            setState(() => _opening = false);
            // Not on top of whatever the user moved on to: another tab, or a
            // sheet.
            if (!TickerMode.valuesOf(context).enabled ||
                Navigator.of(context, rootNavigator: true).canPop()) {
              return;
            }
            _cubit.health == null
                ? context.pushNamed(Routes.questionnaire)
                : showScoreSheet(context, _cubit.answers,
                    onSaveReadings: _cubit.saveReadings);
          },
          onCheckIn: _cubit.saveCheckIn,
          measured: _measured,
          onConnectHealth: !_phone.supported || _phone.isOn
              ? null
              : () async {
                  final on = await _phone.set(true);
                  if (!context.mounted) return;
                  if (on) return _readHealth();
                  ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(PhoneHealth.refused)));
                },
          onSaveStreak: _cubit.saveStreak,
          onProgress: () => showProgressSheet(context, _cubit.answers),
          onRemind: _reminders.isOn(Reminder.checkIn)
              ? null
              : () async {
                  final on = await _reminders.set(Reminder.checkIn, true);
                  if (!context.mounted) return;
                  setState(() {});
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(on
                          ? "We'll remind you at 9 each morning"
                          : notificationsOff)));
                },
        ),
      );
}

/// Generates starter tasks with Gemini whenever the user has a health profile
/// but no active tasks. If Gemini fails, the next visit tries again.
Future<void> _addStarterTasks(UserCubit cubit, ChatCubit chat) async {
  if (!await cubit.needsTasks()) return;
  await chat.loadHealthProfile();
  for (final task in await chat.suggestTasks()) {
    await cubit.addTask(task.name, task.hours);
  }
}
