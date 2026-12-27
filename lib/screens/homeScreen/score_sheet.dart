import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../routes/router.dart';
import '../../ui/bloom.dart';
import '../../utils/health_score.dart';

Future<void> showScoreSheet(BuildContext context, HealthScore score) =>
    showBloomSheet(
      context,
      (sheet) => ScoreView(
        score: score,
        onUpdate: () {
          Navigator.pop(sheet);
          context.pushNamed(MyAppRouteConstants.userHeathProfile);
        },
      ),
    );

/// Shows where every point of the health score came from.
class ScoreView extends StatelessWidget {
  const ScoreView({super.key, required this.score, required this.onUpdate});
  final HealthScore score;
  final VoidCallback onUpdate;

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
                'using your own answers. Blood pressure, cholesterol and blood '
                'sugar also matter but need a test. Tasks never change this '
                'score. This is not a diagnosis.',
                style: TextStyle(fontSize: 14, height: 1.5, color: Bloom.muted),
              ),
              const SizedBox(height: 20),
              PressScale(
                child: FilledButton(
                    onPressed: onUpdate,
                    child: const Text('Update my answers')),
              ),
            ],
          ),
        ),
      );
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
