import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:embelia/core/bloom.dart';
import 'package:embelia/features/health/check_ins.dart';
import 'package:embelia/features/health/phone_health.dart';

const _moodIcons = [
  Icons.sentiment_very_dissatisfied_rounded,
  Icons.sentiment_dissatisfied_rounded,
  Icons.sentiment_neutral_rounded,
  Icons.sentiment_satisfied_rounded,
  Icons.sentiment_very_satisfied_rounded,
];

(String, IconData)? _mood(CheckIn c) {
  if (c.mood == null) return null;
  final i = (c.mood! - 1).clamp(0, 4);
  return (moodNames[i], _moodIcons[i]);
}

/// Three taps a day, or one with the phone's health app, then the week so far.
class CheckInCard extends StatefulWidget {
  const CheckInCard(
      {super.key,
      required this.checkIns,
      required this.onSave,
      this.measured,
      this.onConnect,
      required this.onProgress,
      this.onRemind});
  final CheckIns checkIns;

  /// Shows the new check-in at once, and fails if it could not be stored.
  /// `typed` is the part that didn't come from the phone's health app.
  final Future<void> Function(CheckIn, {required CheckIn typed}) onSave;

  /// What the phone's health app knows about today, which saves asking.
  final CheckIn? measured;

  /// Connects the phone's health app. Null when it is on already, or not on this phone.
  final VoidCallback? onConnect;

  final VoidCallback onProgress;

  /// Turns on the morning reminder. Null when it is on already.
  final VoidCallback? onRemind;

  @override
  State<CheckInCard> createState() => _CheckInCardState();
}

class _CheckInCardState extends State<CheckInCard> {
  double? _sleep;
  int? _minutes;
  bool _again = false;

  /// The user would rather answer than use what the phone says.
  bool _manual = false;

  CheckIn? get _measured => _manual ? null : widget.measured;
  String? _error;

  void _pick(VoidCallback set) {
    HapticFeedback.selectionClick();
    setState(() {
      _error = null;
      set();
    });
  }

  Future<void> _finish(int mood) async {
    final done = (
      sleep: _sleep ?? _measured?.sleep,
      minutes: _minutes ?? _measured?.minutes,
      mood: mood
    );
    final typed = (sleep: _sleep, minutes: _minutes, mood: null);
    _pick(() {
      _sleep = _minutes = null;
      _again = _manual = false;
    });
    try {
      await widget.onSave(done, typed: typed);
    } catch (_) {
      if (mounted) {
        setState(() => _error = "We couldn't save that. Please try again.");
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final asking = _again || widget.checkIns.on(DateTime.now())?.mood == null;
    final step = !asking
        ? 3
        : (_sleep ?? _measured?.sleep) == null
            ? 0
            : (_minutes ?? _measured?.minutes) == null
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
                      _chip(switch (h) { 4 => '≤4', 10 => '10+', _ => '$h' },
                          () => _pick(() => _sleep = h.toDouble()),
                          say: h == 4 ? '4 or less' : null),
                  ]),
                1 => _ask('How many minutes were you active yesterday?', [
                    for (final m in [0, 15, 30, 45, 60])
                      _chip(switch (m) { 0 => 'None', 60 => '60+', _ => '$m' },
                          () => _pick(() => _minutes = m)),
                  ]),
                2 => _ask('How do you feel this morning?', [
                    for (final (i, icon) in _moodIcons.indexed)
                      _chip(moodNames[i], () => _finish(i + 1), icon: icon),
                  ]),
                _ => _week(),
              },
              if (step == 2 && _measured != null) ..._fromHealth(_measured!),
              if (step < 2 && widget.onConnect != null)
                _links([_link('Use ${PhoneHealth.label}', widget.onConnect!)]),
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
        Row(children: [
          for (final (i, chip) in chips.indexed) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(child: chip),
          ],
        ]),
      ];

  /// Shares one row with the others, so its text shrinks before it wraps.
  Widget _chip(String label, VoidCallback onTap,
          {IconData? icon, String? say}) =>
      FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
            minimumSize: Size(0, icon == null ? 52 : 68),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            backgroundColor: Colors.white,
            foregroundColor: Bloom.ink),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) Icon(icon, size: 28),
            Text(label,
                semanticsLabel: say,
                style: icon == null ? null : const TextStyle(fontSize: 14)),
          ]),
        ),
      );

  List<Widget> _fromHealth(CheckIn m) => [
        const SizedBox(height: 12),
        Text(
            'From ${PhoneHealth.label}: ${[
              if (m.sleep != null) '${m.sleep} hours of sleep',
              if (m.minutes != null) '${m.minutes} active minutes yesterday',
            ].join(', ')}.',
            style: const TextStyle(fontSize: 15, height: 1.4)),
        _links([_link('Change', () => _pick(() => _manual = true))]),
      ];

  /// Lines the labels up with the text above.
  Widget _links(List<Widget> links) => Transform.translate(
      offset: const Offset(-12, 0), child: Wrap(children: links));

  List<Widget> _week() {
    final now = DateTime.now();
    final words = MaterialLocalizations.of(context);
    final days = widget.checkIns.last(7, now);
    final week = widget.checkIns.week(now);
    final more = CheckIns.needed -
        max(days.where((d) => d.$2?.sleep != null).length,
            days.where((d) => d.$2?.minutes != null).length);
    final facts = [
      if (week.sleep != null) 'slept ${week.sleep} hours a night',
      if (week.minutes != null)
        'were active about ${week.minutes} minutes a week',
    ];
    return [
      Row(children: [
        for (final (day, c) in days)
          Expanded(
            child: Semantics(
              label: '${words.formatMediumDate(day)}: '
                  '${c == null ? 'no check-in' : _mood(c)?.$1 ?? 'from ${PhoneHealth.label}'}',
              excludeSemantics: true,
              child: Column(children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: switch (c?.mood) {
                        null => c == null ? Colors.white : Bloom.sky,
                        <= 2 => Bloom.coral,
                        3 => Bloom.butter,
                        _ => Bloom.mint,
                      }),
                  child: c == null
                      ? null
                      : Icon(_mood(c)?.$2 ?? Icons.check_rounded, size: 24),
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
        facts.isEmpty
            ? '$more more ${more == 1 ? 'check-in' : 'check-ins'} this week '
                'and your health score will use your real days.'
            : widget.checkIns.pattern(now) ??
                'You ${facts.join(' and ')}. Your score uses this.',
        style: const TextStyle(fontSize: 15, height: 1.4),
      ),
      _links([
        // One row holds two links, and there is little to see in the first days.
        if (widget.onRemind != null && facts.isEmpty)
          _link('Remind me daily', widget.onRemind!)
        else
          _link('See progress', widget.onProgress),
        _link('Redo today', () => _pick(() => _again = true)),
      ]),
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
