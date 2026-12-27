import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:embelia/authentication/cubit/user_data_firebase_cubit.dart';
import 'package:embelia/geminiAI/chat_bot_cubit.dart';
import 'package:embelia/routes/router.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../authentication/user_auth.dart';
import '../../ui/add_task_sheet.dart';
import '../../utils/constants.dart';
import '../../utils/notification_service.dart';
import '../../utils/score_engine.dart';
import 'home_view.dart';
import 'score_sheet.dart';
import 'settings_sheet.dart';

/// Loads the signed-in user's data and hands it to [HomeView].
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final _cubit = context.read<UserDataFirebaseCubit>();
  final _subs = <StreamSubscription<Object?>>[];
  Timer? _minute;

  /// Null until loaded. Kept across the cubit's loading states so the screen
  /// updates in place instead of flashing a spinner.
  UserDataFirebaseLoaded? _data;
  List<TaskRecord>? _tasks;
  List<Recommendation>? _recommended;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    // Every read/write here needs a live Firebase session (the Firestore rules
    // require request.auth != null). If the session is gone, userEmail falls
    // back to a stored email and every read would be denied, so go to sign-in.
    if (FirebaseAuth.instance.currentUser == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.goNamed(MyAppRouteConstants.initialScreen);
      });
      return;
    }
    NotificationServices()
        .start()
        .catchError((Object e) => logger.e('Reminders failed: $e'));
    _load();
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
    final chat = context.read<ChatBotCubit>();
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    setState(() => _failed = false);

    final db = FirebaseFirestore.instance;
    _subs
      ..add(db
          .collection('users')
          .doc(UserAuth().userEmail)
          .collection('totalTask')
          .snapshots()
          .listen(
            (s) => setState(() => _tasks = [
                  for (final d in s.docs) TaskRecord.fromMap(d.data(), id: d.id)
                ]),
            onError: _fail,
          ))
      ..add(db.collection('recommendedTasks').snapshots().listen(
        (s) => setState(() => _recommended = [
              for (final d in s.docs)
                (
                  name: '${d.data()['taskName']}',
                  // Stored as text in some documents.
                  hours: double.tryParse('${d.data()['taskTotalTime']}') ?? 1
                )
            ]),
        onError: (Object e) {
          logger.e('recommendedTasks failed: $e');
          setState(() => _recommended = const []);
        },
      ));

    try {
      await _cubit.init();
      if (!mounted) return;
      if (!await _cubit.doesUserHealthProfileExist()) {
        if (mounted) context.goNamed(MyAppRouteConstants.userHeathProfile);
        return;
      }
      await UserAuth().getUserName();
      if (!mounted) return;
      setState(() {});
      await _addStarterTasks(_cubit, chat);
    } catch (e) {
      _fail(e);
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
    super.dispose();
  }

  void _onUserData(BuildContext context, UserDataFirebaseState state) {
    if (state is! UserDataFirebaseLoaded) return;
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
  Widget build(BuildContext context) =>
      BlocListener<UserDataFirebaseCubit, UserDataFirebaseState>(
        listener: _onUserData,
        child: HomeView(
          name: UserAuth.displayName,
          data: _data,
          tasks: _tasks,
          recommended: _recommended,
          failed: _failed && _data == null,
          onRetry: _load,
          onComplete: _cubit.completeTask,
          onAddRecommended: (r) => addTask(_cubit, r.name, r.hours),
          onAddTask: () => showAddTaskSheet(context),
          onProfile: () => showSettingsSheet(context),
          onScore: () {
            _data?.health == null
                ? context.pushNamed(MyAppRouteConstants.userHeathProfile)
                : showScoreSheet(context, _cubit.answers,
                    onSaveReadings: _cubit.saveReadings);
          },
          onCheckIn: _cubit.saveCheckIn,
          onRemind: Reminder.checkIn.isOn
              ? null
              : () async {
                  final on = await setReminder(Reminder.checkIn, true);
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
Future<void> _addStarterTasks(
    UserDataFirebaseCubit cubit, ChatBotCubit chat) async {
  if (!await cubit.shouldGenerateRecommendedTasks()) return;
  await chat.getUserDataForGemini();
  final tasks = await chat.getRecommendationTasks();
  for (var i = 0; tasks.containsKey('taskName$i'); i++) {
    await addTask(cubit, tasks['taskName$i'].toString(),
        (tasks['taskLength$i'] as num?)?.toDouble() ?? 1.0);
  }
}
