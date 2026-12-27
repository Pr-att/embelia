import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../authentication/user_auth.dart';
import '../../geminiAI/chat_bot_cubit.dart';
import '../../localStorage/local_storage.dart';
import '../../ui/bloom.dart';
import '../../utils/constants.dart';
import '../../utils/notification_service.dart';
import 'auth_cubit.dart';

Future<void> showSettingsSheet(BuildContext context) => showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 600),
      builder: (context) => BlocBuilder<AuthCubit, AuthState>(
        builder: (context, state) => SettingsView(
          name: UserAuth.displayName,
          email: '${UserAuth().userEmail ?? ''}',
          reminder: LocalStorage.getBool('waterReminder') ?? false,
          signingOut: state is AuthLoading,
          error: state is AuthError ? "Couldn't sign out. Try again." : null,
          onReminder: _setReminder,
          onSignOut: () async {
            context.read<ChatBotCubit>().reset();
            final auth = context.read<AuthCubit>();
            // Signing out clears saved settings, so stop the reminder too.
            await _setReminder(false);
            if (context.mounted) await auth.signOut(context);
          },
        ),
      ),
    );

/// Returns whether the reminder is on afterwards.
Future<bool> _setReminder(bool on) async {
  try {
    final notifications = NotificationServices();
    on
        ? await notifications.scheduleNotification(
            'Water break', 'Time for a glass of water')
        : await notifications.cancelNotification();
    await LocalStorage.setBool('waterReminder', on);
    return on;
  } catch (e) {
    logger.e('Water reminder failed: $e');
    return !on;
  }
}

class SettingsView extends StatefulWidget {
  const SettingsView(
      {super.key,
      required this.name,
      required this.email,
      required this.reminder,
      required this.signingOut,
      this.error,
      required this.onReminder,
      required this.onSignOut});

  final String name;
  final String email;
  final bool reminder;
  final bool signingOut;
  final String? error;
  final Future<bool> Function(bool) onReminder;
  final VoidCallback onSignOut;

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  late bool _reminder = widget.reminder;

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(widget.name, style: Bloom.title),
              const SizedBox(height: 2),
              Text(widget.email,
                  style: const TextStyle(fontSize: 15, color: Bloom.muted)),
              const SizedBox(height: 20),
              Material(
                color: Bloom.mist,
                borderRadius: BorderRadius.circular(28),
                clipBehavior: Clip.antiAlias,
                child: SwitchListTile.adaptive(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
                  activeTrackColor: Bloom.blue,
                  title: const Text('Water reminder',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  subtitle: const Text('Every hour',
                      style: TextStyle(fontSize: 14, color: Bloom.muted)),
                  value: _reminder,
                  onChanged: (on) async {
                    setState(() => _reminder = on);
                    final now = await widget.onReminder(on);
                    if (mounted) setState(() => _reminder = now);
                  },
                ),
              ),
              if (widget.error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Text(widget.error!,
                      style: const TextStyle(
                          color: Bloom.error, fontWeight: FontWeight.w600)),
                ),
              const SizedBox(height: 14),
              TextButton.icon(
                onPressed: widget.signingOut ? null : widget.onSignOut,
                icon: const Icon(Icons.logout_rounded, size: 20),
                label: Text(widget.signingOut ? 'Signing out' : 'Sign out'),
              ),
            ],
          ),
        ),
      );
}
