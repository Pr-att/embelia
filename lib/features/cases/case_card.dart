import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:embelia/core/bloom.dart';
import 'package:embelia/features/cases/cases.dart';
import 'package:embelia/features/health/check_ins.dart';
import 'package:embelia/features/health/streak.dart';

const _heading = TextStyle(fontSize: 17, fontWeight: FontWeight.w800);
const _body = TextStyle(fontSize: 15, height: 1.4);

const _endings = {
  Ending.likely: 'Likely a link',
  Ending.cleared: 'Looks innocent',
  Ending.open: 'Not enough to tell',
};

/// The open case: today's question, how far it is, or its verdict.
class CaseCard extends StatefulWidget {
  const CaseCard(
      {super.key,
      required this.cases,
      required this.checkIns,
      required this.onClue,
      required this.onOpen,
      required this.onRestart});

  final Cases cases;
  final CheckIns checkIns;
  final ValueChanged<bool> onClue;

  /// Opens a case, or closes the open one when null.
  final ValueChanged<Mystery?> onOpen;

  /// Clears the clues of the open case.
  final VoidCallback onRestart;

  @override
  State<CaseCard> createState() => _CaseCardState();
}

class _CaseCardState extends State<CaseCard> {
  bool _again = false;

  /// The case about to be started over. Asked twice, as it clears three weeks
  /// of answers.
  Mystery? _restarting;

  void _choose() => showBloomSheet(
        context,
        (sheet) => MysteryList(
          cases: widget.cases,
          checkIns: widget.checkIns,
          onOpen: (m) {
            Navigator.pop(sheet);
            widget.onOpen(m);
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    final file = widget.cases.open;
    final verdict = file?.verdict(widget.checkIns);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
      decoration: BoxDecoration(
          color: Bloom.mint, borderRadius: BorderRadius.circular(32)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(file?.mystery.title ?? 'Be your own detective', style: _heading),
          const SizedBox(height: 6),
          if (file == null)
            const Text(
                'Pick a question about yourself. Answer one yes or no a day, '
                'and your own days give a hint.',
                style: _body)
          else if (verdict != null)
            ..._verdict(file, verdict)
          else
            ..._clue(file),
          Transform.translate(
            // Lines the label up with the text above.
            offset: const Offset(-12, 0),
            child: Wrap(children: [
              _link(
                  file == null
                      ? 'See the questions'
                      : verdict == null
                          ? 'Change case'
                          : 'Next case',
                  _choose),
              if (file != null && verdict != null)
                _link(
                    _restarting == file.mystery
                        ? 'Clear these answers?'
                        : 'Start over', () {
                  final sure = _restarting == file.mystery;
                  setState(() => _restarting = sure ? null : file.mystery);
                  if (sure) widget.onRestart();
                }),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _link(String label, VoidCallback onTap) => TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
            foregroundColor: Bloom.blue,
            padding: const EdgeInsets.symmetric(horizontal: 12)),
        child: Text(label),
      );

  List<Widget> _clue(CaseFile file) {
    final today = dayKey(DateTime.now());
    final clue = file.clues[today];
    final done = file.usable(widget.checkIns).length;
    return [
      Semantics(
        label: '$done of ${CaseFile.needed} clues',
        excludeSemantics: true,
        child: Row(children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                  value: done / CaseFile.needed,
                  minHeight: 10,
                  color: Bloom.coral,
                  backgroundColor: Colors.white),
            ),
          ),
          const SizedBox(width: 10),
          Text('$done of ${CaseFile.needed}',
              style:
                  const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        ]),
      ),
      const SizedBox(height: 12),
      if (widget.checkIns.byDay[today]?.mood == null)
        const Text("Check in first, then comes today's clue.", style: _body)
      else if (clue == null || _again) ...[
        Text(file.mystery.question, style: _body),
        const SizedBox(height: 10),
        Row(children: [
          for (final yes in [true, false]) ...[
            if (!yes) const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: () {
                  HapticFeedback.selectionClick();
                  setState(() => _again = false);
                  widget.onClue(yes);
                },
                style: FilledButton.styleFrom(
                    backgroundColor: Colors.white, foregroundColor: Bloom.ink),
                child: Text(yes ? 'Yes' : 'No'),
              ),
            ),
          ],
        ]),
      ] else
        Row(children: [
          Expanded(
            child: Text(
                'Today: ${clue ? file.mystery.yes : file.mystery.no}. '
                'The next clue comes tomorrow.',
                style: _body),
          ),
          TextButton(
              onPressed: () => setState(() => _again = true),
              child: const Text('Change')),
        ]),
    ];
  }

  List<Widget> _verdict(CaseFile file, Verdict v) {
    final m = file.mystery;
    final max = m.lifts ? 5.0 : 10.0;
    return [
      for (final (label, value, color) in [
        (m.yes, v.yes, Bloom.coral),
        (m.no, v.no, Bloom.sky)
      ])
        if (value != null) ...[
          Row(children: [
            Expanded(child: Text(label, style: _body)),
            Text(m.say(value),
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
                value: (value / max).clamp(0, 1),
                minHeight: 14,
                color: color,
                backgroundColor: Colors.white),
          ),
          const SizedBox(height: 10),
        ],
      Text(_endings[v.ending]!, style: _heading),
      const SizedBox(height: 2),
      Text(
          switch (v.ending) {
            Ending.likely => m.lifts
                ? '${m.yes} and a better mood went together. A hint, not proof.'
                : '${m.yes} and shorter nights went together. A hint, not proof.',
            Ending.cleared => m.lifts
                ? 'If it lifts your mood, then by less than one step.'
                : 'If it costs you sleep, then less than an hour a night.',
            Ending.open => v.yes == null || v.no == null
                ? 'Every day was the same, so there is nothing to compare.'
                : 'The difference could be chance. Many cases end like this.',
          },
          style: _body),
    ];
  }
}

class MysteryList extends StatelessWidget {
  const MysteryList(
      {super.key,
      required this.cases,
      required this.checkIns,
      required this.onOpen});
  final Cases cases;
  final CheckIns checkIns;
  final ValueChanged<Mystery?> onOpen;

  String _status(Mystery m) {
    final file = cases.files[m];
    if (file == null) return '21 days, one tap a day';
    final verdict = file.verdict(checkIns);
    if (verdict != null) {
      return '${_endings[verdict.ending]}. Tap to see it';
    }
    return '${file.usable(checkIns).length} of ${CaseFile.needed} clues';
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Pick a case', style: Bloom.title),
              const SizedBox(height: 6),
              const Text(
                  "Live as you always do. A missed day doesn't matter, and "
                  'everything is worked out on your phone.',
                  style: TextStyle(fontSize: 15, color: Bloom.muted)),
              const SizedBox(height: 14),
              for (final m in Mystery.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    tileColor:
                        m == cases.open?.mystery ? Bloom.mint : Bloom.mist,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(26)),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                    title: Text(m.title,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                    subtitle: Text(_status(m),
                        style:
                            const TextStyle(fontSize: 14, color: Bloom.muted)),
                    onTap: () => onOpen(m),
                  ),
                ),
              if (cases.open != null)
                TextButton(
                    onPressed: () => onOpen(null),
                    child: const Text('Put the case away')),
            ],
          ),
        ),
      );
}
