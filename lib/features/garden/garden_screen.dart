import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:embelia/app/router.dart';
import 'package:embelia/core/bloom.dart';
import 'package:embelia/core/local_storage.dart';
import 'package:embelia/core/logger.dart';
import 'package:embelia/features/account/auth_service.dart';
import 'package:embelia/features/account/settings_sheet.dart';
import 'package:embelia/features/garden/garden.dart';
import 'package:embelia/features/garden/garden_view.dart';
import 'package:embelia/features/health/streak.dart';
import 'package:embelia/features/post/flower_post.dart';
import 'package:embelia/features/post/post_sheets.dart';
import 'package:embelia/features/reminders/reminder_service.dart';
import 'package:embelia/features/user/user_cubit.dart';

/// Hands the check-ins that home loads, and the flowers from friends, to
/// [GardenView].
class GardenScreen extends StatefulWidget {
  const GardenScreen({super.key});

  /// Where the day of the last guest said hello to is kept, on this phone.
  static const greetedKey = 'greeted';

  @override
  State<GardenScreen> createState() => _GardenScreenState();
}

class _GardenScreenState extends State<GardenScreen> {
  late final _post = context.read<FlowerPost>();
  late final _storage = context.read<LocalStorage>();
  late final _reminders = context.read<ReminderService>();
  StreamSubscription<List<Friend>>? _sub;
  Timer? _minute;
  List<Friend>? _friends;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (!context.read<AuthService>().hasSession) return;
    _sub = _post.friends().listen(
      (f) => setState(() {
        _friends = f;
        _failed = false;
      }),
      onError: (Object e) {
        logger.e('Flower Post failed: $e');
        setState(() => _failed = true);
      },
    );
    // Lets today's guest in, and the next day begin.
    _minute =
        Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _sub?.cancel();
    _minute?.cancel();
    super.dispose();
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _remind(Garden garden) async {
    final on = await _reminders.set(Reminder.guest, true);
    if (on) await _reminders.guestAt(garden.arrival(DateTime.now()));
    if (!mounted) return;
    setState(() {});
    _say(on ? "We'll tell you when someone lands" : notificationsOff);
  }

  void _send(Friend friend) => showBloomSheet(
        context,
        (sheet) => SendFlowerForm(
          friend: friend,
          onSend: (kind, note) {
            Navigator.pop(sheet);
            _say('Your flower is on its way to ${friend.name}');
            // Not awaited: offline it only finishes after reconnecting.
            _post.send(friend, kind: kind, note: note).catchError((Object e) {
              logger.e('Sending a flower failed: $e');
              if (mounted) _say("We couldn't send your flower. Try again.");
            });
          },
        ),
      );

  void _addFriend() => showBloomSheet(
        context,
        (_) => FriendsForm(
            friends: _friends ?? const [],
            onInvite: _post.invite,
            onJoin: _post.join,
            onRemove: _post.remove),
      );

  @override
  Widget build(BuildContext context) => BlocBuilder<UserCubit, UserState>(
        buildWhen: (_, state) => state is UserLoaded || state is UserFailed,
        builder: (context, state) {
          final now = DateTime.now();
          final garden = state is UserLoaded
              ? Garden(state.checkIns,
                  owner: context.read<AuthService>().email ?? '')
              : null;
          return GardenView(
            garden: garden,
            failed: state is UserFailed,
            now: now,
            greeted: _storage.getString(GardenScreen.greetedKey) == dayKey(now),
            onGreet: () async {
              await _storage.setString(GardenScreen.greetedKey, dayKey(now));
              if (mounted) setState(() {});
            },
            onCheckIn: () => context.goNamed(Routes.home),
            onRemind: garden == null || _reminders.isOn(Reminder.guest)
                ? null
                : () => _remind(garden),
            friends: _friends,
            postFailed: _failed,
            onSend: _send,
            onAddFriend: _addFriend,
          );
        },
      );
}
