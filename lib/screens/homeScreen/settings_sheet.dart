import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../authentication/user_auth.dart';
import '../../geminiAI/chat_bot_cubit.dart';
import '../../ui/bloom.dart';
import '../../utils/constants.dart';
import '../../utils/notification_service.dart';
import 'auth_cubit.dart';

Future<void> showSettingsSheet(BuildContext context) => showBloomSheet(
      context,
      (context) => BlocBuilder<AuthCubit, AuthState>(
        builder: (context, state) => SettingsView(
          name: UserAuth.displayName,
          email: '${UserAuth().userEmail ?? ''}',
          reminders: {for (final r in Reminder.values) r: r.isOn},
          signingOut: state is AuthLoading,
          error: state is AuthError ? "Couldn't sign out. Try again." : null,
          onReminder: setReminder,
          onSignOut: () async {
            context.read<ChatBotCubit>().reset();
            final auth = context.read<AuthCubit>();
            // Signing out clears saved settings, so stop the reminders too.
            for (final r in Reminder.values) {
              await setReminder(r, false);
            }
            if (context.mounted) await auth.signOut(context);
          },
        ),
      ),
    );

const notificationsOff =
    "Allow notifications for Embelia in your phone's settings first.";

/// Returns whether the reminder is on afterwards.
Future<bool> setReminder(Reminder reminder, bool on) async {
  try {
    return await NotificationServices().set(reminder, on);
  } catch (e) {
    logger.e('Reminder failed: $e');
    return !on;
  }
}

class SettingsView extends StatefulWidget {
  const SettingsView(
      {super.key,
      required this.name,
      required this.email,
      required this.reminders,
      required this.signingOut,
      this.error,
      required this.onReminder,
      required this.onSignOut});

  final String name;
  final String email;
  final Map<Reminder, bool> reminders;
  final bool signingOut;
  final String? error;
  final Future<bool> Function(Reminder, bool) onReminder;
  final VoidCallback onSignOut;

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  late final _on = {...widget.reminders};
  bool _refused = false;

  Future<void> _toggle(Reminder r, bool on) async {
    setState(() => _on[r] = on);
    final now = await widget.onReminder(r, on);
    if (!mounted) return;
    setState(() {
      _on[r] = now;
      _refused = on && !now;
    });
  }

  Widget _switch(Reminder r, String title, String when) =>
      SwitchListTile.adaptive(
        contentPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
        activeTrackColor: Bloom.blue,
        title: Text(title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        subtitle: Text(when,
            style: const TextStyle(fontSize: 14, color: Bloom.muted)),
        value: _on[r] ?? false,
        onChanged: (on) => _toggle(r, on),
      );

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: SafeArea(
          top: false,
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
                child: Column(children: [
                  _switch(
                      Reminder.checkIn, 'Morning check-in', 'Daily at 9 am'),
                  _switch(Reminder.water, 'Water reminder',
                      'Every 2 hours, 9 am to 9 pm'),
                ]),
              ),
              if (_refused)
                const Padding(
                  padding: EdgeInsets.only(top: 14),
                  child: Text(notificationsOff,
                      style: TextStyle(
                          color: Bloom.error, fontWeight: FontWeight.w600)),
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
