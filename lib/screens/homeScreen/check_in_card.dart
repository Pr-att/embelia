import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ui/bloom.dart';
import '../../utils/check_ins.dart';

const _moods = [
  ('Rough', Icons.sentiment_very_dissatisfied_rounded),
  ('Low', Icons.sentiment_dissatisfied_rounded),
  ('Okay', Icons.sentiment_neutral_rounded),
  ('Good', Icons.sentiment_satisfied_rounded),
  ('Great', Icons.sentiment_very_satisfied_rounded),
];

/// Three taps a day, then the week so far.
class CheckInCard extends StatefulWidget {
  const CheckInCard(
      {super.key, required this.checkIns, required this.onSave, this.onRemind});
  final CheckIns checkIns;

  /// Shows the new check-in at once, and fails if it could not be stored.
  final Future<void> Function(CheckIn) onSave;

  /// Turns on the morning reminder. Null when it is on already.
  final VoidCallback? onRemind;

  @override
  State<CheckInCard> createState() => _CheckInCardState();
}

class _CheckInCardState extends State<CheckInCard> {
  double? _sleep;
  int? _minutes;
  bool _again = false;
  String? _error;

  void _pick(VoidCallback set) {
    HapticFeedback.selectionClick();
    setState(() {
      _error = null;
      set();
    });
  }

  Future<void> _finish(int mood) async {
    final done = (sleep: _sleep!, minutes: _minutes!, mood: mood);
    _pick(() {
      _sleep = _minutes = null;
      _again = false;
    });
    try {
      await widget.onSave(done);
    } catch (_) {
      if (mounted) {
        setState(() => _error = "We couldn't save that. Please try again.");
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final asking = _again || widget.checkIns.on(DateTime.now()) == null;
    final step = !asking
        ? 3
        : _sleep == null
            ? 0
            : _minutes == null
                ? 1
                : 2;
    final still = reduceMotion(context);
    return AnimatedContainer(
      duration: still ? Duration.zero : const Duration(milliseconds: 300),
      padding: EdgeInsets.fromLTRB(20, 18, 20, asking ? 18 : 6),
      decoration: BoxDecoration(
          color: asking ? Bloom.butter : Bloom.mist,
          borderRadius: BorderRadius.circular(32)),
      child: AnimatedSize(
        duration: still ? Duration.zero : const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: AnimatedSwitcher(
          duration: still ? Duration.zero : const Duration(milliseconds: 220),
          child: Column(
            key: ValueKey(step),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...switch (step) {
                0 => _ask('How many hours did you sleep?', [
                    for (var h = 4; h <= 10; h++)
                      _chip(
                          h == 4
                              ? '4 or less'
                              : h == 10
                                  ? '10+'
                                  : '$h',
                          () => _pick(() => _sleep = h.toDouble())),
                  ]),
                1 => _ask('How many minutes were you active yesterday?', [
                    for (final m in [0, 15, 30, 45, 60])
                      _chip(
                          m == 0
                              ? 'None'
                              : m == 60
                                  ? '60+'
                                  : '$m',
                          () => _pick(() => _minutes = m)),
                  ]),
                2 => _ask('How do you feel this morning?', [
                    for (final (i, (label, icon)) in _moods.indexed)
                      _chip(label, () => _finish(i + 1), icon: icon),
                  ]),
                _ => _week(),
              },
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(_error!,
                      style: const TextStyle(
                          color: Bloom.error, fontWeight: FontWeight.w700)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static const _heading = TextStyle(fontSize: 17, fontWeight: FontWeight.w800);

  List<Widget> _ask(String question, List<Widget> chips) => [
        Text(question, style: _heading),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: chips),
      ];

  Widget _chip(String label, VoidCallback onTap, {IconData? icon}) =>
      FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            backgroundColor: Colors.white,
            foregroundColor: Bloom.ink),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 22), const SizedBox(width: 6)],
          Text(label),
        ]),
      );

  List<Widget> _week() {
    final now = DateTime.now();
    final words = MaterialLocalizations.of(context);
    final days = widget.checkIns.last(7, now);
    final week = widget.checkIns.week(now);
    final more = CheckIns.needed - days.where((d) => d.$2 != null).length;
    return [
      Row(children: [
        for (final (day, c) in days)
          Expanded(
            child: Semantics(
              label: '${words.formatMediumDate(day)}: '
                  '${c == null ? 'no check-in' : _moods[(c.mood - 1).clamp(0, 4)].$1}',
              excludeSemantics: true,
              child: Column(children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: switch (c?.mood) {
                        null => Colors.white,
                        <= 2 => Bloom.coral,
                        3 => Bloom.butter,
                        _ => Bloom.mint,
                      }),
                  child: c == null
                      ? null
                      : Icon(_moods[(c.mood - 1).clamp(0, 4)].$2, size: 24),
                ),
                const SizedBox(height: 4),
                Text(words.narrowWeekdays[day.weekday % 7],
                    textScaler: TextScaler.noScaling,
                    style: const TextStyle(fontSize: 13, color: Bloom.muted)),
              ]),
            ),
          ),
      ]),
      const SizedBox(height: 12),
      Text(
        week == null
            ? '$more more ${more == 1 ? 'check-in' : 'check-ins'} this week '
                'and your health score will use your real days.'
            : widget.checkIns.pattern(now) ??
                'You slept ${week.sleep} hours a night and were active about '
                    '${week.minutes} minutes a week. Your score uses this.',
        style: const TextStyle(fontSize: 15, height: 1.4),
      ),
      // Lines the labels up with the text above.
      Transform.translate(
        offset: const Offset(-12, 0),
        child: Wrap(children: [
          if (widget.onRemind != null)
            _link('Remind me daily', widget.onRemind!),
          _link('Redo today', () => _pick(() => _again = true)),
        ]),
      ),
    ];
  }

  Widget _link(String label, VoidCallback onTap) => TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
            foregroundColor: Bloom.blue,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            textStyle: const TextStyle(
                fontFamily: Bloom.font,
                fontSize: 15,
                fontWeight: FontWeight.w700)),
        child: Text(label),
      );
}
