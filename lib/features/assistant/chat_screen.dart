import 'package:embelia/features/assistant/chat_cubit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'package:embelia/core/bloom.dart';
import 'package:embelia/features/health/phone_health.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _tts = FlutterTts();
  late final _cubit = context.read<ChatCubit>();

  /// The reply being read aloud, if any.
  String? _speaking;

  @override
  void initState() {
    super.initState();
    _tts.setCompletionHandler(() {
      if (mounted) setState(() => _speaking = null);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The tab stays alive when hidden, so go quiet when the user leaves it.
    if (!TickerMode.valuesOf(context).enabled) {
      _quiet();
      _speaking = null;
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _cubit.cancelListening());
    }
  }

  @override
  void dispose() {
    _quiet();
    super.dispose();
  }

  Future<void> _quiet() async {
    if (_speaking == null) return;
    await _tts.stop();
    // Lets music that was turned down for us come back up.
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      await _tts.setSharedInstance(false);
    }
  }

  Future<void> _speak(String text) async {
    final again = _speaking == text;
    final quiet = _quiet();
    setState(() => _speaking = again ? null : text);
    await quiet;
    if (again) return;
    // The microphone would hear it, and take the sound away on an iPhone.
    await _cubit.cancelListening();
    // Without this an iPhone's silent switch mutes it.
    await _tts.setIosAudioCategory(IosTextToSpeechAudioCategory.playback,
        [IosTextToSpeechAudioCategoryOptions.duckOthers]);
    final phone = PlatformDispatcher.instance.locale.toLanguageTag();
    for (final language in [_indian(text) ?? phone, phone, 'en-US']) {
      if (await _tts.setLanguage(language) == 1) break;
    }
    // Stopped, or left the chat, in the meantime.
    if (mounted && _speaking == text) await _tts.speak(text);
  }

  /// The language of [text] if it is in an Indian script, whose letters an
  /// English voice skips. The scripts follow each other in Unicode, 128 places
  /// each.
  static String? _indian(String text) {
    const languages = ['hi', 'bn', 'pa', 'gu', 'or', 'ta', 'te', 'kn', 'ml'];
    for (final rune in text.runes) {
      final script = (rune - 0x900) >> 7;
      if (script >= 0 && script < languages.length) {
        return '${languages[script]}-IN';
      }
    }
    return null;
  }

  Future<void> _mic(bool listening) async {
    if (listening) return _cubit.stopListening();
    await _quiet();
    if (!mounted) return;
    setState(() => _speaking = null);
    await _cubit.startListening();
  }

  @override
  Widget build(BuildContext context) => BlocConsumer<ChatCubit, ChatState>(
        listener: (context, state) {
          if (state is ChatReplied &&
              state.spoken &&
              TickerMode.valuesOf(context).enabled) {
            _speak(state.message);
          }
        },
        builder: (context, state) => ChatView(
          messages: _cubit.messages,
          state: state,
          speaking: _speaking,
          onSend: _cubit.send,
          onRetry: _cubit.retry,
          onSpeak: _speak,
          onMic: () => _mic(state is ChatListening),
        ),
      );
}

class ChatView extends StatefulWidget {
  const ChatView(
      {super.key,
      required this.messages,
      required this.state,
      required this.speaking,
      required this.onSend,
      required this.onRetry,
      required this.onSpeak,
      required this.onMic});

  final List<ChatMessage> messages;
  final ChatState state;
  final String? speaking;
  final ValueChanged<String> onSend;
  final VoidCallback onRetry;
  final ValueChanged<String> onSpeak;
  final VoidCallback onMic;

  @override
  State<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<ChatView> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  static const _starters = ['Plan my day', 'Help me sleep', 'I feel stressed'];

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send(String text) {
    if (text.trim().isEmpty || widget.state is ChatLoading) return;
    _input.clear();
    widget.onSend(text.trim());
    if (_scroll.hasClients) {
      _scroll.animateTo(0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final side = gutter(context);
    return Column(children: [
      BlockHeader(
        color: Bloom.mint,
        child: SizedBox(
          height: 84,
          child: Stack(clipBehavior: Clip.none, children: [
            const Positioned(right: -14, top: -34, child: Flower(size: 150)),
            Align(
              alignment: const Alignment(-1, 0.1),
              child:
                  Text('Assistant', style: Bloom.title.copyWith(fontSize: 30)),
            ),
          ]),
        ),
      ),
      Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusScope.of(context).unfocus(),
          child: widget.messages.isEmpty && widget.state is! ChatFailed
              ? _empty(side)
              : _conversation(side),
        ),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(
            side, 8, side, MediaQuery.paddingOf(context).bottom + 12),
        child: _composer(),
      ),
    ]);
  }

  Widget _empty(double side) => Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: side, vertical: 16),
          child: Column(children: [
            const Text('How are you feeling today?',
                textAlign: TextAlign.center, style: Bloom.title),
            const SizedBox(height: 8),
            const Text('Type below, or tap the microphone and talk.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 16,
                    fontStyle: FontStyle.italic,
                    color: Bloom.muted)),
            const SizedBox(height: 22),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in _starters)
                  PressScale(
                    child: TextButton(
                      onPressed: () => _send(s),
                      style: TextButton.styleFrom(
                          backgroundColor: Bloom.butter,
                          padding: const EdgeInsets.symmetric(horizontal: 18)),
                      child: Text(s),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 22),
            Text(
                'Not a doctor. It sees your answers, test results, tasks, '
                'streak and the check-ins you enter, but not ${PhoneHealth.label}.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, color: Bloom.muted)),
          ]),
        ),
      );

  Widget _conversation(double side) {
    final messages = widget.messages;
    final state = widget.state;
    final Widget? tail = switch (state) {
      ChatLoading() => const _Bubble(
          color: Bloom.mist, fromUser: false, child: FlowerSpinner(size: 30)),
      ChatFailed(:final message, :final canRetry) => Notice(message,
          action: canRetry ? 'Try again' : null, onAction: widget.onRetry),
      _ => null,
    };
    // Reversed so new messages stay in view; shrink-wrapped so a short chat
    // starts at the top.
    return Align(
      alignment: Alignment.topCenter,
      child: ListView.builder(
        controller: _scroll,
        reverse: true,
        shrinkWrap: true,
        padding: EdgeInsets.fromLTRB(side, 20, side, 8),
        itemCount: messages.length + (tail == null ? 0 : 1),
        itemBuilder: (_, i) {
          if (tail != null) {
            if (i == 0) {
              return Entrance(key: ValueKey(state.runtimeType), child: tail);
            }
            i--;
          }
          final index = messages.length - 1 - i;
          return Entrance(
              key: ValueKey(index), child: _message(messages[index]));
        },
      ),
    );
  }

  Widget _message(ChatMessage m) {
    if (m.fromUser) {
      return _Bubble(
        color: Bloom.blue,
        fromUser: true,
        child: Text(m.text,
            style: const TextStyle(
                fontSize: 16,
                height: 1.4,
                fontWeight: FontWeight.w500,
                color: Colors.white)),
      );
    }
    final speaking = widget.speaking == m.text;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Bubble(
        color: Bloom.mist,
        fromUser: false,
        child: SelectableText(m.text,
            style: const TextStyle(fontSize: 16, height: 1.5)),
      ),
      TextButton.icon(
        onPressed: () => widget.onSpeak(m.text),
        style: TextButton.styleFrom(
            foregroundColor: Bloom.blue,
            textStyle: const TextStyle(
                fontFamily: Bloom.font,
                fontSize: 15,
                fontWeight: FontWeight.w700)),
        icon: Icon(speaking ? Icons.stop_rounded : Icons.volume_up_outlined,
            size: 20),
        label: Text(speaking ? 'Stop' : 'Read aloud'),
      ),
      const SizedBox(height: 6),
    ]);
  }

  Widget _composer() {
    final state = widget.state;
    final listening = state is ChatListening;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
          color: listening ? Bloom.butter : Bloom.mist,
          borderRadius: BorderRadius.circular(30)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: listening
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                  child: Text(state.words.isEmpty ? 'Listening' : state.words,
                      style: const TextStyle(
                          fontSize: 16, fontStyle: FontStyle.italic)),
                )
              : TextField(
                  controller: _input,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: ChatCubit.maxQuestion,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.send,
                  onSubmitted: _send,
                  decoration: const InputDecoration(
                    hintText: 'Ask about your health',
                    counterText: '',
                    filled: false,
                    focusedBorder: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.fromLTRB(16, 13, 8, 13),
                  ),
                ),
        ),
        IconButton(
          tooltip: listening ? 'Finish' : 'Speak',
          onPressed: state is ChatLoading ? null : widget.onMic,
          icon: Icon(listening ? Icons.stop_rounded : Icons.mic_none_rounded),
          style: IconButton.styleFrom(
              fixedSize: const Size(48, 48),
              backgroundColor: listening ? Bloom.ink : null,
              foregroundColor: listening ? Colors.white : Bloom.muted),
        ),
        if (!listening) ...[
          const SizedBox(width: 2),
          PressScale(
            child: IconButton(
              tooltip: 'Send',
              onPressed: state is ChatLoading ? null : () => _send(_input.text),
              icon: const Icon(Icons.arrow_upward_rounded),
              style: IconButton.styleFrom(
                  fixedSize: const Size(48, 48),
                  backgroundColor: Bloom.blue,
                  foregroundColor: Colors.white),
            ),
          ),
        ],
      ]),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(
      {required this.color, required this.fromUser, required this.child});
  final Color color;
  final bool fromUser;
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
        alignment: fromUser ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: EdgeInsets.fromLTRB(
              fromUser ? 44 : 0, 0, fromUser ? 0 : 24, fromUser ? 12 : 0),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(28),
              topRight: const Radius.circular(28),
              bottomLeft: Radius.circular(fromUser ? 28 : 8),
              bottomRight: Radius.circular(fromUser ? 8 : 28),
            ),
          ),
          child: child,
        ),
      );
}
