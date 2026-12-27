import 'package:embelia/core/format.dart';
import 'package:embelia/features/health/check_ins.dart';

/// A 0–100 score for everyday health habits, and the reasons behind it.
///
/// Uses the published points of the American Heart Association's Life's
/// Essential 8 for sleep, activity, nicotine and BMI. The total is the plain
/// average of the parts, as in the original.
/// https://odphp.health.gov/healthypeople/objectives-and-data/browse-objectives/heart-disease-and-stroke/improve-cardiovascular-health-adults-hds-01/data-methodology
///
/// Where this differs from the original, on purpose:
///  * Blood pressure, cholesterol and blood sugar are left out: they need a test.
///  * Diet is one question (fruit and vegetables against the WHO's five a day)
///    instead of a full dietary recall.
///  * Being underweight loses points. The original only looks at high BMI.
///
/// Age, illness, mental health, family history and job never change the score,
/// and neither do completed tasks. It moves only when these habits do.
///
/// Sleep and activity come from the last week of daily check-ins when there are
/// enough of them, and from the questionnaire otherwise.
class HealthScore {
  const HealthScore(this.parts);
  final List<ScorePart> parts;

  int get total =>
      (parts.fold(0, (sum, p) => sum + p.points) / parts.length).round();

  static const smoking = {
    'Never smoked': 100,
    'Quit over 5 years ago': 75,
    // The page above leaves this one blank; 50 is from the original paper.
    'Quit 1 to 5 years ago': 50,
    'Quit under a year ago': 25,
    'I vape': 25,
    'I smoke': 0,
  };

  /// Scores the questionnaire [answers]. Null when an answer is missing, such
  /// as in profiles from before this score existed: no number beats a made-up
  /// one.
  static HealthScore? from(Map<String, dynamic> answers, {DateTime? now}) {
    double? number(String id) => double.tryParse('${answers[id]}');
    final week = CheckIns.from(answers).week(now ?? DateTime.now());
    String from(Object? real) => real == null ? '' : ', from your last week';
    final sleep = week.sleep ?? number('Avg. Hours of Sleep');
    final minutes =
        week.minutes?.toDouble() ?? number('Weekly Activity Minutes');
    final portions = number('Fruit and Vegetables');
    final height = number('Height');
    final weight = number('Weight');
    final smokes = answers['Smoking Habits'];
    final smokingPoints = smoking[smokes];
    if (sleep == null ||
        minutes == null ||
        portions == null ||
        height == null ||
        height <= 0 ||
        weight == null ||
        smokingPoints == null) {
      return null;
    }
    final bmi = weight / (height * height / 10000);

    return HealthScore([
      ScorePart(
          'Sleep',
          '${trimNumber(sleep)} hours a night${from(week.sleep)}',
          _sleep(sleep),
          'Aim for 7 to 9 hours.'),
      ScorePart(
          'Activity',
          '${trimNumber(minutes)} minutes a week${from(week.minutes)}',
          _activity(minutes),
          'Aim for 150 minutes a week.'),
      ScorePart('Smoking', '$smokes', smokingPoints,
          'Your points rise the longer you stay smoke-free.'),
      ScorePart('Fruit and veg', '${trimNumber(portions)} portions a day',
          (portions / 5 * 100).clamp(0, 100).round(), 'Aim for 5 portions.'),
      ScorePart('Weight', 'BMI ${bmi.toStringAsFixed(1)}', _bmi(bmi),
          'A doctor can help you find a healthy weight.'),
    ]);
  }

  static int _sleep(double hours) => switch (hours) {
        < 4 => 0,
        < 5 => 20,
        < 6 => 40,
        < 7 => 70,
        < 9 => 100,
        < 10 => 90,
        _ => 40,
      };

  static int _activity(double minutes) => switch (minutes) {
        <= 0 => 0,
        < 30 => 20,
        < 60 => 40,
        < 90 => 60,
        < 120 => 80,
        < 150 => 90,
        _ => 100,
      };

  static int _bmi(double bmi) => switch (bmi) {
        // Ours: the WHO's grades of thinness.
        < 16 => 0,
        < 17 => 30,
        < 18.5 => 70,
        // Published points.
        < 25 => 100,
        < 30 => 70,
        < 35 => 30,
        < 40 => 15,
        _ => 0,
      };
}

/// One habit's share of the score: what the user [answer]ed, the [points] it
/// earned out of 100, and what would raise it.
class ScorePart {
  const ScorePart(this.name, this.answer, this.points, this.tip);
  final String name;
  final String answer;
  final int points;
  final String tip;
}
