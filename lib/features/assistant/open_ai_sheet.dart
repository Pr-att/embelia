import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:embelia/features/assistant/chat_cubit.dart';
import 'package:embelia/features/assistant/open_ai.dart';
import 'package:embelia/core/bloom.dart';
import 'package:embelia/core/logger.dart';
import 'package:embelia/features/health/phone_health.dart';

Future<void> showOpenAiSheet(BuildContext home) {
  final chat = home.read<ChatCubit>();
  final openAi = home.read<OpenAi>();
  final wasOn = openAi.isOn;
  return showBloomSheet(
    home,
    (context) => OpenAiForm(
      on: wasOn,
      onSave: (key) async {
        try {
          await openAi.check(key);
          // Closed meanwhile: they changed their mind, or signed out.
          if (!context.mounted) return null;
          await openAi.turnOn(key);
        } on OpenAiException catch (e) {
          return e.message;
        } catch (e) {
          logger.e('Saving the key failed: $e');
          return "We couldn't save your key on this phone.";
        }
        if (!wasOn) chat.clearChat();
        if (context.mounted) Navigator.pop(context);
        return null;
      },
      onRemove: () async {
        await openAi
            .turnOff()
            .catchError((Object e) => logger.e('Removing the key failed: $e'));
        chat.clearChat();
        if (context.mounted) Navigator.pop(context);
      },
    ),
  );
}

/// Lets the user run the assistant on their own OpenAI account.
class OpenAiForm extends StatefulWidget {
  const OpenAiForm(
      {super.key,
      required this.on,
      required this.onSave,
      required this.onRemove});

  final bool on;

  /// Returns what went wrong, or null.
  final Future<String?> Function(String key) onSave;
  final VoidCallback onRemove;

  @override
  State<OpenAiForm> createState() => _OpenAiFormState();
}

class _OpenAiFormState extends State<OpenAiForm> {
  final _key = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final key = _key.text.trim();
    // A stray space or line break would make an invalid request header.
    if (!RegExp(r'^sk-[\x21-\x7E]+$').hasMatch(key)) {
      setState(() => _error = 'Paste the whole key. It starts with sk-');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.onSave(key);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
            24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Use your own OpenAI key', style: Bloom.title),
              const SizedBox(height: 10),
              Text(
                'Your chats, health answers, test results and progress then go to '
                'OpenAI instead of Google. ${PhoneHealth.label} data is never sent. OpenAI '
                'charges your account for each reply, separately from any '
                'ChatGPT plan. The key is stored only on this phone.',
                style: const TextStyle(fontSize: 16, height: 1.5),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _key,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                    labelText: widget.on ? 'Replace your key' : 'OpenAI key',
                    hintText: 'sk-'),
                onSubmitted: (_) => _save(),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(_error!,
                        style: const TextStyle(
                            color: Bloom.error, fontWeight: FontWeight.w600)),
                  ),
                ),
              const SizedBox(height: 20),
              PressScale(
                child: FilledButton(
                  onPressed: _save,
                  child: _busy
                      ? const FlowerSpinner(size: 32)
                      : const Text('Check and save'),
                ),
              ),
              const SizedBox(height: 6),
              widget.on
                  ? TextButton(
                      onPressed: _busy ? null : widget.onRemove,
                      child: const Text('Remove key and use Gemini'),
                    )
                  : TextButton(
                      onPressed: () => launchUrl(
                          Uri.https('platform.openai.com', '/api-keys'),
                          mode: LaunchMode.externalApplication),
                      child: const Text('Get a key from OpenAI'),
                    ),
            ],
          ),
        ),
      );
}
