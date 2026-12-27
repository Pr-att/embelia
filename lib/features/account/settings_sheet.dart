import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:embelia/app/router.dart';
import 'package:embelia/features/account/auth_service.dart';
import 'package:embelia/features/assistant/open_ai.dart';
import 'package:embelia/core/bloom.dart';
import 'package:embelia/features/health/phone_health.dart';
import 'package:embelia/features/reminders/reminder_service.dart';
import 'package:embelia/features/account/account_cubit.dart';
import 'package:embelia/features/account/delete_account_sheet.dart';
import 'package:embelia/features/assistant/open_ai_sheet.dart';

Future<void> showSettingsSheet(BuildContext home) => showBloomSheet(
      home,
      (context) => BlocBuilder<AccountCubit, AccountState>(
        builder: (context, state) {
          final auth = context.read<AuthService>();
          final reminders = context.read<ReminderService>();
          final health = context.read<PhoneHealth>();
          return SettingsView(
            name: auth.displayName,
            email: auth.email ?? '',
            reminders: {for (final r in Reminder.values) r: reminders.isOn(r)},
            signingOut: state is AccountLoading,
            error:
                state is AccountFailed ? "Couldn't sign out. Try again." : null,
            onReminder: reminders.set,
            onSignOut: () async {
              // Taken now: the sheet may be gone by the time this finishes.
              final router = GoRouter.of(home);
              if (await context.read<AccountCubit>().signOut()) {
                router.goNamed(Routes.signIn);
              }
            },
            phoneHealth: health.supported ? health.isOn : null,
            onPhoneHealth: health.set,
            ownAi: context.read<OpenAi>().isOn,
            onAssistant: () {
              Navigator.pop(context);
              showOpenAiSheet(home);
            },
            onDelete: () {
              Navigator.pop(context);
              showDeleteAccountSheet(home);
            },
          );
        },
      ),
    );

const notificationsOff =
    "Allow notifications for Embelia in your phone's settings first.";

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
      this.phoneHealth,
      required this.onPhoneHealth,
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

  /// Whether the phone's health app is connected. Null on phones without it.
  final bool? phoneHealth;
  final Future<bool> Function(bool) onPhoneHealth;

  /// Whether the assistant uses the user's own OpenAI key.
  final bool ownAi;
  final VoidCallback onAssistant;
  final VoidCallback onDelete;

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  late final _on = {...widget.reminders};
  late bool _health = widget.phoneHealth ?? false;
  String? _problem;

  Future<void> _toggle(Reminder r, bool on) async {
    setState(() => _on[r] = on);
    final now = await widget.onReminder(r, on);
    if (!mounted) return;
    setState(() {
      _on[r] = now;
      _problem = on && !now ? notificationsOff : null;
    });
  }

  Future<void> _toggleHealth(bool on) async {
    setState(() => _health = on);
    final now = await widget.onPhoneHealth(on);
    if (!mounted) return;
    setState(() {
      _health = now;
      _problem = on && !now ? PhoneHealth.refused : null;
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
                  if (widget.phoneHealth != null)
                    _switch(
                        PhoneHealth.label,
                        'Fills in your sleep and activity',
                        _health,
                        _toggleHealth),
                  for (final (r, title, detail) in const [
                    (Reminder.checkIn, 'Morning check-in', 'Daily at 9 am'),
                    (
                      Reminder.guest,
                      'Garden guests',
                      'When someone lands on your flower'
                    ),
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
              if (_problem != null)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Text(_problem!,
                      style: const TextStyle(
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
