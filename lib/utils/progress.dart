import 'check_ins.dart';
import 'score_engine.dart';

/// Something that can be followed from day to day. [top] is where its chart
/// ends, and [goal] a level worth reaching.
enum Track {
  score('Score', 100),
  sleep('Sleep', 12, goal: 7, about: 'The dashed line marks 7 hours.'),
  active('Active', 90,
      goal: 150 / 7,
      about: 'The dashed line marks 150 minutes a week, spread over 7 days.'),
  mood('Mood', 5);

  const Track(this.label, this.top, {this.goal, this.about});
  final String label;
  final double top;
  final double? goal;
  final String? about;

  /// Where each day's health score is kept in the user's record, by local date.
  static const scoresField = 'scores';

  static const days = 30;

  /// The days with a value, oldest first, as days before today and the value.
  List<({int ago, double value})> points(
      Map<String, dynamic> answers, DateTime now) {
    final scores = answers[scoresField];
    final checkIns = CheckIns.from(answers);
    num? on(DateTime day) {
      if (this == score) {
        final v =
            scores is Map ? scores[ScoreEngine.localDateString(day)] : null;
        return v is num ? v : null;
      }
      final c = checkIns.on(day);
      return switch (this) {
        sleep => c?.sleep,
        active => c?.minutes,
        _ => c?.mood,
      };
    }

    return [
      for (var ago = days - 1; ago >= 0; ago--)
        if (on(DateTime(now.year, now.month, now.day - ago)) case final v?)
          (ago: ago, value: v.toDouble())
    ];
  }

  /// One day's value in words.
  String say(double v) => switch (this) {
        score => '${v.round()}',
        sleep => '${_trim(v)} hours',
        active => '${v.round()} min',
        mood => const [
            'Rough',
            'Low',
            'Okay',
            'Good',
            'Great'
          ][(v.round() - 1).clamp(0, 4)],
      };

  /// What the last 30 days add up to, or null with too little to compare.
  String? summary(List<({int ago, double value})> points) {
    if (points.length < 2) return null;
    if (this == score) {
      final change = (points.last.value - points.first.value).round();
      final since = '${points.first.ago - points.last.ago} days';
      if (change == 0) return 'The same as $since earlier.';
      return '${change > 0 ? 'Up' : 'Down'} ${change.abs()} in $since.';
    }
    final average =
        points.map((p) => p.value).reduce((a, b) => a + b) / points.length;
    return this == mood
        ? 'Mostly ${say(average).toLowerCase()} over ${points.length} days.'
        : 'Average ${say((average * 10).round() / 10)} over ${points.length} days.';
  }

  static String _trim(double v) => v % 1 == 0 ? '${v.toInt()}' : '$v';
}
