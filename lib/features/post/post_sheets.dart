import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:embelia/core/bloom.dart';
import 'package:embelia/features/garden/blossom.dart';
import 'package:embelia/features/post/flower_post.dart';

const _heading = TextStyle(fontSize: 17, fontWeight: FontWeight.w800);
const _error = TextStyle(color: Bloom.error, fontWeight: FontWeight.w700);

Widget _sheet(BuildContext context, List<Widget> children) =>
    SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children),
      ),
    );

Widget _pill(String label, bool on, VoidCallback onTap) => Semantics(
      selected: on,
      child: FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 18),
            backgroundColor: on ? Bloom.ink : Bloom.mist,
            foregroundColor: on ? Colors.white : Bloom.ink),
        child: Text(label),
      ),
    );

/// Picks a flower and a note for [friend]. The flower isn't the one of the day,
/// because that would give away the mood.
class SendFlowerForm extends StatefulWidget {
  const SendFlowerForm({super.key, required this.friend, required this.onSend});
  final Friend friend;
  final void Function(int kind, int note) onSend;

  @override
  State<SendFlowerForm> createState() => _SendFlowerFormState();
}

class _SendFlowerFormState extends State<SendFlowerForm> {
  int _kind = 3;
  int _note = 0;

  @override
  Widget build(BuildContext context) => _sheet(context, [
        Text('A flower for ${widget.friend.name}', style: Bloom.title),
        const SizedBox(height: 16),
        Center(child: Blossom(_kind, size: 150)),
        const SizedBox(height: 12),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (final (i, name) in blossomNames.indexed)
            Expanded(
              child: Semantics(
                button: true,
                selected: i == _kind,
                label: name,
                child: InkResponse(
                  onTap: () => setState(() => _kind = i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    height: 56,
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i == _kind ? Bloom.sky : Bloom.mist),
                    child: Center(child: Blossom(i, size: 38)),
                  ),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 18),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (i, note) in flowerNotes.indexed)
            _pill(note, i == _note, () => setState(() => _note = i)),
        ]),
        const SizedBox(height: 20),
        FilledButton(
            onPressed: () => widget.onSend(_kind, _note),
            child: const Text('Send')),
        const SizedBox(height: 10),
        const Text(
            'They see your name, the flower and the note. Nothing about your '
            'health.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: Bloom.muted)),
      ]);
}

/// Invites someone, answers an invitation, or removes someone.
class FriendsForm extends StatefulWidget {
  const FriendsForm(
      {super.key,
      required this.friends,
      required this.onInvite,
      required this.onJoin,
      required this.onRemove});

  final List<Friend> friends;

  /// Gives a new code. Fails without a connection.
  final Future<String> Function() onInvite;

  /// Returns what went wrong, or null.
  final Future<String?> Function(String code) onJoin;
  final Future<void> Function(Friend) onRemove;

  @override
  State<FriendsForm> createState() => _FriendsFormState();
}

class _FriendsFormState extends State<FriendsForm> {
  late final _friends = [...widget.friends.where((f) => f.name != null)];

  /// An invitation nobody answered yet is used again.
  late String? _code =
      widget.friends.where((f) => f.name == null).firstOrNull?.code;
  final _typed = TextEditingController();
  bool _busy = false;
  String? _problem;
  String? _done;

  /// Asked again before removing.
  Friend? _removing;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _problem = _done = null;
    });
    try {
      await action();
    } catch (_) {
      _problem = "We couldn't reach the server. Check your connection.";
    }
    if (mounted) setState(() => _busy = false);
  }

  /// Offline this only finishes after reconnecting, but it does then, so waiting
  /// too long is no failure.
  Future<void> _remove(Friend friend) => widget
      .onRemove(friend)
      .timeout(const Duration(seconds: 15), onTimeout: () {});

  Future<void> _share() async {
    final text = 'Let\'s send each other flowers in Embelia. In the app, open '
        'Garden, tap Add someone and enter this code: $_code';
    if (await launchUrl(Uri.https('wa.me', '/', {'text': text}),
        mode: LaunchMode.externalApplication)) {
      return;
    }
    throw StateError('nothing opened');
  }

  @override
  Widget build(BuildContext context) => _sheet(context, [
        const Text('Add someone', style: Bloom.title),
        const SizedBox(height: 6),
        const Text(
            'Family or a friend with Embelia. One code is for one person.',
            style: TextStyle(fontSize: 15, color: Bloom.muted)),
        const SizedBox(height: 18),
        if (_code == null)
          FilledButton(
            onPressed: _busy
                ? null
                : () => _run(() async => _code = await widget
                    .onInvite()
                    .timeout(const Duration(seconds: 15))),
            child: const Text('Get a code'),
          )
        else ...[
          Container(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
            decoration: BoxDecoration(
                color: Bloom.mint, borderRadius: BorderRadius.circular(28)),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SelectableText(
                  '${_code!.substring(0, 4)} ${_code!.substring(4, 8)} ${_code!.substring(8)}',
                  style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.5)),
            ),
          ),
          const SizedBox(height: 10),
          FilledButton(
              onPressed: _busy ? null : () => _run(_share),
              child: const Text('Send on WhatsApp')),
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: _code!));
              if (mounted) setState(() => _done = 'Copied');
            },
            child: const Text('Copy the code'),
          ),
          TextButton(
            onPressed: _busy
                ? null
                : () => _run(() async {
                      await _remove(Friend(code: _code!));
                      _code = null;
                    }),
            style: TextButton.styleFrom(foregroundColor: Bloom.error),
            child: const Text('Cancel this code'),
          ),
        ],
        const SizedBox(height: 20),
        const Text('Did you get a code?', style: _heading),
        const SizedBox(height: 10),
        TextField(
          controller: _typed,
          textCapitalization: TextCapitalization.characters,
          autocorrect: false,
          enableSuggestions: false,
          decoration: const InputDecoration(hintText: 'Enter it here'),
        ),
        const SizedBox(height: 10),
        FilledButton(
          onPressed: _busy
              ? null
              : () => _run(() async {
                    _problem = await widget
                        .onJoin(_typed.text)
                        .timeout(const Duration(seconds: 15));
                    if (_problem != null) return;
                    _typed.clear();
                    _done = 'Done. They are in your garden now.';
                  }),
          style: FilledButton.styleFrom(
              backgroundColor: Bloom.sky, foregroundColor: Bloom.ink),
          child: const Text('Add them'),
        ),
        if (_problem ?? _done case final text?)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Semantics(
              liveRegion: true,
              child: Text(text,
                  style: _problem != null ? _error : _heading,
                  textAlign: TextAlign.center),
            ),
          ),
        if (_friends.isNotEmpty) ...[
          const SizedBox(height: 22),
          const Text('Your people', style: _heading),
          for (final f in _friends)
            Row(children: [
              Expanded(
                  child: Text(f.name!, style: const TextStyle(fontSize: 16))),
              TextButton(
                onPressed: _busy
                    ? null
                    : () {
                        if (_removing != f) {
                          return setState(() => _removing = f);
                        }
                        _run(() async {
                          await _remove(f);
                          _friends.remove(f);
                        });
                      },
                style: TextButton.styleFrom(foregroundColor: Bloom.error),
                child: Text(_removing == f ? 'Remove for both?' : 'Remove'),
              ),
            ]),
        ],
      ]);
}
