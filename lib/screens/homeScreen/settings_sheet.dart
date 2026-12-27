import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../authentication/user_auth.dart';
import '../../geminiAI/chat_bot_cubit.dart';
import '../../geminiAI/open_ai.dart';
import '../../ui/bloom.dart';
import '../../utils/apple_health.dart';
import '../../utils/constants.dart';
import '../../utils/notification_service.dart';
import 'auth_cubit.dart';
import 'delete_account_sheet.dart';
import 'open_ai_sheet.dart';

Future<void> showSettingsSheet(BuildContext home) => showBloomSheet(
      home,
      (context) => BlocBuilder<AuthCubit, AuthState>(
        builder: (context, state) => SettingsView(
          name: UserAuth.displayName,
          email: '${UserAuth().userEmail ?? ''}',
          reminders: {for (final r in Reminder.values) r: r.isOn},
          signingOut: state is AuthLoading,
          error: state is AuthError ? "Couldn't sign out. Try again." : null,
          onReminder: setReminder,
          onSignOut: () async {
            final auth = context.read<AuthCubit>();
            await forgetUser(context);
            if (context.mounted) await auth.signOut(context);
          },
          appleHealth: AppleHealth.supported ? AppleHealth.isOn : null,
          onAppleHealth: AppleHealth.set,
          ownAi: OpenAi.isOn,
          onAssistant: () {
            Navigator.pop(context);
            showOpenAiSheet(home);
          },
          onDelete: () {
            Navigator.pop(context);
            showDeleteAccountSheet(home);
          },
        ),
      ),
    );

/// Drops what this phone holds of the user besides their saved settings, which
/// signing out clears.
Future<void> forgetUser(BuildContext context) async {
  context.read<ChatBotCubit>().reset();
  await OpenAi.turnOff()
      .catchError((Object e) => logger.e('Removing the key failed: $e'));
  for (final r in Reminder.values) {
    await setReminder(r, false);
  }
}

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
      required this.onSignOut,
      this.appleHealth,
      required this.onAppleHealth,
      required this.ownAi,
      required this.onAssistant,
      required this.onDelete});

  final String name;
  final String email;
  final Map<Reminder, bool> reminders;
  final bool signingOut;
  final String? error;
  final Future<bool> Function(Reminder, bool) onReminder;
  final VoidCallback onSignOut;

  /// Whether Apple Health is connected. Null on phones without it.
  final bool? appleHealth;
  final Future<bool> Function(bool) onAppleHealth;

  /// Whether the assistant uses the user's own OpenAI key.
  final bool ownAi;
  final VoidCallback onAssistant;
  final VoidCallback onDelete;

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  late final _on = {...widget.reminders};
  late bool _health = widget.appleHealth ?? false;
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

  Widget _switch(
          String title, String detail, bool value, ValueChanged<bool> set) =>
      SwitchListTile.adaptive(
        contentPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
        activeTrackColor: Bloom.blue,
        title: Text(title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        subtitle: Text(detail,
            style: const TextStyle(fontSize: 14, color: Bloom.muted)),
        value: value,
        onChanged: set,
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
                  if (widget.appleHealth != null)
                    _switch('Apple Health', 'Fills in your sleep and activity',
                        _health, (on) async {
                      setState(() => _health = on);
                      final now = await widget.onAppleHealth(on);
                      if (mounted) setState(() => _health = now);
                    }),
                  for (final (r, title, detail) in const [
                    (Reminder.checkIn, 'Morning check-in', 'Daily at 9 am'),
                    (
                      Reminder.water,
                      'Water reminder',
                      'Every 2 hours, 9 am to 9 pm'
                    ),
                  ])
                    _switch(
                        title, detail, _on[r] ?? false, (on) => _toggle(r, on)),
                  ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
                    title: const Text('Assistant',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                    subtitle: Text(
                        widget.ownAi
                            ? 'OpenAI, with your own key'
                            : 'Google Gemini',
                        style:
                            const TextStyle(fontSize: 14, color: Bloom.muted)),
                    trailing: const Icon(Icons.chevron_right_rounded,
                        color: Bloom.muted),
                    onTap: widget.onAssistant,
                  ),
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
              TextButton(
                onPressed: widget.signingOut ? null : widget.onDelete,
                style: TextButton.styleFrom(foregroundColor: Bloom.error),
                child: const Text('Delete account'),
              ),
            ],
          ),
        ),
      );
}
