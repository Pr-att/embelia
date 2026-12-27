import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:embelia/app/router.dart';
import 'package:embelia/core/bloom.dart';
import 'package:embelia/features/health/health_score.dart';
import 'package:embelia/features/health/heart_score.dart';
import 'package:embelia/features/health/readings_sheet.dart';

/// Explains the score for [answers], which must hold every answer it needs.
Future<void> showScoreSheet(BuildContext context, Map<String, dynamic> answers,
        {required Future<void> Function(Map<String, dynamic>)
            onSaveReadings}) =>
    showBloomSheet(
      context,
      (sheet) => ScoreView(
        score: HealthScore.from(answers)!,
        heart: HeartScore.from(answers),
        needsAnswers: answers[HeartScore.conditionsField] == null,
        onReadings: () async {
          Navigator.pop(sheet);
          Map<String, dynamic>? saved;
          await showBloomSheet(
            context,
            (form) => ReadingsForm(
              initial: HeartScore.readings(answers),
              onSave: (readings) async {
                await onSaveReadings(readings);
                saved = readings;
                if (form.mounted) Navigator.pop(form);
              },
            ),
          );
          // Back to the score, to show what the results changed.
          if (saved == null || !context.mounted) return;
          await showScoreSheet(context, {...answers, HeartScore.field: saved},
              onSaveReadings: onSaveReadings);
        },
        onUpdate: () {
          Navigator.pop(sheet);
          context.pushNamed(Routes.questionnaire);
        },
      ),
    );

/// Shows where every point of the health score came from.
class ScoreView extends StatelessWidget {
  const ScoreView(
      {super.key,
      required this.score,
      required this.heart,
      this.needsAnswers = false,
      required this.onUpdate,
      required this.onReadings});
  final HealthScore score;

  /// Null when the model can't estimate it for this person.
  final HeartScore? heart;

  /// The profile is from before the question about conditions.
  final bool needsAnswers;
  final VoidCallback onUpdate;
  final VoidCallback onReadings;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Why ${score.total}?', style: Bloom.title),
              const SizedBox(height: 4),
              const Text('The average of five habits, each out of 100.',
                  style: TextStyle(
                      fontSize: 15,
                      fontStyle: FontStyle.italic,
                      color: Bloom.muted)),
              const SizedBox(height: 20),
              for (final p in score.parts) _Part(p),
              const Text(
                'Based on the American Heart Association\'s Life\'s Essential 8, '
                'using your own answers. Tasks never change this score. This is '
                'not a diagnosis.',
                style: TextStyle(fontSize: 14, height: 1.5, color: Bloom.muted),
              ),
              const SizedBox(height: 20),
              PressScale(
                child: FilledButton(
                    onPressed: onUpdate,
                    child: const Text('Update my answers')),
              ),
              const SizedBox(height: 20),
              _HeartCard(
                  heart: heart,
                  needsAnswers: needsAnswers,
                  onReadings: onReadings),
            ],
          ),
        ),
      );
}

/// The second, separate number: the full heart score, part of it estimated.
class _HeartCard extends StatelessWidget {
  const _HeartCard(
      {required this.heart,
      required this.needsAnswers,
      required this.onReadings});
  final HeartScore? heart;
  final bool needsAnswers;
  final VoidCallback onReadings;

  @override
  Widget build(BuildContext context) {
    final heart = this.heart;
    final measured = heart?.measured ?? const [];
    final estimated = heart?.estimated ?? const [];
    const small = TextStyle(fontSize: 14, height: 1.5, color: Bloom.ink);
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
          color: Bloom.sky, borderRadius: BorderRadius.circular(28)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Full heart score',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        if (heart != null) ...[
          const SizedBox(height: 4),
          Text(
              heart.low == heart.high
                  ? '${heart.total}'
                  : '${heart.low} to ${heart.high}',
              style: Bloom.title),
          if (estimated.isNotEmpty)
            const Text('Estimate',
                style: TextStyle(fontSize: 15, fontStyle: FontStyle.italic)),
        ],
        const SizedBox(height: 8),
        Text(
          heart == null
              ? 'This adds blood pressure, cholesterol and blood sugar. '
                  '${needsAnswers ? 'To estimate them we need your answer to a '
                      'new question. Tap "Update my answers".' : 'We can only '
                      'estimate them for ages 20 to 79, so add all three '
                      'results to see your score.'}'
              : [
                  'This adds blood pressure, cholesterol and blood sugar to '
                      'your habits.',
                  if (measured.isNotEmpty)
                    'Your test results: ${measured.join(', ')}.',
                  if (estimated.isNotEmpty)
                    '${measured.isEmpty ? 'All three are' : 'The rest is'} '
                        'estimated from your answers, using US survey data. '
                        'That can miss a real problem, so get tested '
                        'even if it looks good. Not for use in pregnancy.',
                ].join(' '),
          style: small,
        ),
        if (heart?.urgent ?? false) ...[
          const SizedBox(height: 10),
          const Text(
            'Your blood pressure reading is very high. Rest for five minutes '
            'and measure again. If it is still this high, contact a doctor '
            'today. With chest pain, breathlessness, weakness, or trouble '
            'seeing or speaking, call emergency services now.',
            style: TextStyle(
                fontSize: 14,
                height: 1.5,
                fontWeight: FontWeight.w700,
                color: Bloom.error),
          ),
        ],
        const SizedBox(height: 16),
        PressScale(
          child: FilledButton(
            onPressed: onReadings,
            style: FilledButton.styleFrom(
                backgroundColor: Colors.white, foregroundColor: Bloom.ink),
            child: Text(measured.isEmpty
                ? 'Add my test results'
                : 'Update my test results'),
          ),
        ),
      ]),
    );
  }
}

class _Part extends StatelessWidget {
  const _Part(this.part);
  final ScorePart part;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text(part.name,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              Text('${part.points}',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 6),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: part.points / 100),
              duration: reduceMotion(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => ExcludeSemantics(
                child: LinearProgressIndicator(
                  value: v,
                  minHeight: 10,
                  borderRadius: BorderRadius.circular(5),
                  color: Bloom.coral,
                  backgroundColor: Bloom.mist,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
                part.points == 100
                    ? part.answer
                    : '${part.answer}. ${part.tip}',
                style: const TextStyle(fontSize: 14, color: Bloom.muted)),
          ]),
        ),
      );
}
