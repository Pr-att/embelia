import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:embelia/core/bloom.dart';
import 'package:embelia/features/health/progress.dart';

Future<void> showProgressSheet(
        BuildContext context, Map<String, dynamic> answers) =>
    showBloomSheet(context, (_) => ProgressView(answers: answers));

/// The last 30 days of the health score and the check-ins behind it.
class ProgressView extends StatefulWidget {
  const ProgressView({super.key, required this.answers});
  final Map<String, dynamic> answers;

  @override
  State<ProgressView> createState() => _ProgressViewState();
}

class _ProgressViewState extends State<ProgressView> {
  Track _track = Track.score;

  /// The day being looked at. Null for the latest.
  int? _ago;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final points = _track.points(widget.answers, now);
    final words = MaterialLocalizations.of(context);
    String day(int ago) => switch (ago) {
          0 => 'Today',
          1 => 'Yesterday',
          _ => words.formatShortMonthDay(
              DateTime(now.year, now.month, now.day - ago)),
        };
    final shown = points.isEmpty
        ? null
        : points.firstWhere((p) => p.ago == _ago, orElse: () => points.last);
    final summary = _track.summary(points);
    const small = TextStyle(fontSize: 13, color: Bloom.muted);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Your progress', style: Bloom.title),
            const SizedBox(height: 16),
            BloomTabs(
              labels: [for (final t in Track.values) t.label],
              index: _track.index,
              onChanged: (i) => setState(() {
                _track = Track.values[i];
                _ago = null;
              }),
              track: Bloom.mist,
            ),
            const SizedBox(height: 20),
            if (shown == null)
              const Notice('Check in each morning and your days show up here.')
            else ...[
              Text(_track.say(shown.value),
                  style: const TextStyle(
                      fontSize: 40,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1)),
              Text(day(shown.ago),
                  style: const TextStyle(fontSize: 15, color: Bloom.muted)),
              const SizedBox(height: 16),
              Semantics(
                label: '${_track.label}, last ${Track.days} days. '
                    '${points.map((p) => '${day(p.ago)}: '
                        '${_track.say(p.value)}').join(', ')}',
                child: _Chart(
                  track: _track,
                  points: points,
                  selected: shown.ago,
                  onSelect: (ago) {
                    if (ago == shown.ago) return;
                    HapticFeedback.selectionClick();
                    setState(() => _ago = ago);
                  },
                ),
              ),
              const SizedBox(height: 6),
              ExcludeSemantics(
                child: Row(children: [
                  Text(day(Track.days - 1), style: small),
                  const Spacer(),
                  const Text('Today', style: small),
                ]),
              ),
              const SizedBox(height: 16),
              Text(summary ?? 'This is your first day. It gets good from here.',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700)),
              if (_track.about case final about?) ...[
                const SizedBox(height: 4),
                Text(about,
                    style: const TextStyle(fontSize: 14, color: Bloom.muted)),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// A line over the last 30 days. Touch or drag to read a day.
class _Chart extends StatelessWidget {
  const _Chart(
      {required this.track,
      required this.points,
      required this.selected,
      required this.onSelect});
  final Track track;
  final List<({int ago, double value})> points;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, box) {
        void pick(Offset at) {
          final ago = (1 - at.dx / box.maxWidth) * (Track.days - 1);
          onSelect(points
              .reduce(
                  (a, b) => (a.ago - ago).abs() <= (b.ago - ago).abs() ? a : b)
              .ago);
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => pick(d.localPosition),
          onHorizontalDragUpdate: (d) => pick(d.localPosition),
          child: CustomPaint(
              size: Size(box.maxWidth, 170),
              painter: _ChartPainter(track, points, selected)),
        );
      });
}

class _ChartPainter extends CustomPainter {
  const _ChartPainter(this.track, this.points, this.selected);
  final Track track;
  final List<({int ago, double value})> points;
  final int selected;

  @override
  void paint(Canvas canvas, Size size) {
    // Room for a whole dot at the edges.
    const edge = 6.0;
    final width = size.width - 2 * edge;
    final height = size.height - 2 * edge;
    // A very active day stretches the scale instead of leaving the chart.
    final top = points.map((p) => p.value).fold(track.top, max);
    double y(double v) => edge + height * (1 - v / top);
    Offset at(({int ago, double value}) p) =>
        Offset(edge + width * (1 - p.ago / (Track.days - 1)), y(p.value));

    final grid = Paint()
      ..color = Bloom.mist
      ..strokeWidth = 1.5;
    for (final v in [0.0, top / 2, top]) {
      canvas.drawLine(Offset(0, y(v)), Offset(size.width, y(v)), grid);
    }
    if (track.goal case final goal?) {
      final dash = Paint()
        ..color = Bloom.muted
        ..strokeWidth = 1;
      for (var x = 0.0; x < size.width; x += 8) {
        canvas.drawLine(
            Offset(x, y(goal)), Offset(min(x + 4, size.width), y(goal)), dash);
      }
    }

    final now = points.firstWhere((p) => p.ago == selected);
    canvas.drawLine(
        Offset(at(now).dx, edge),
        Offset(at(now).dx, y(0)),
        Paint()
          ..color = Bloom.sky
          ..strokeWidth = 2);

    // Days without a value stay a gap: a line across would invent them.
    final line = Paint()
      ..color = Bloom.blue
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    for (final (i, p) in points.indexed) {
      final before = i > 0 && points[i - 1].ago == p.ago + 1;
      final after = i + 1 < points.length && points[i + 1].ago == p.ago - 1;
      if (before) canvas.drawLine(at(points[i - 1]), at(p), line);
      if (!before && !after) canvas.drawCircle(at(p), 3.5, line);
    }
    canvas
      ..drawCircle(at(now), 7, Paint()..color = Colors.white)
      ..drawCircle(at(now), 5, line);
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.track != track || old.points != points || old.selected != selected;
}
