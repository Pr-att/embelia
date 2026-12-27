import 'package:embelia/features/health/health_score.dart';
import 'package:embelia/features/health/heart_model.dart';

/// The full Life's Essential 8 score: the five habits of [HealthScore] plus
/// blood pressure, cholesterol and blood sugar.
///
/// A test result the user entered is scored with the published points. For the
/// rest, a model trained by ml/train.py estimates the points from age, sex, BMI
/// and what a doctor has told them. It is a rough guess about one person, so it is only ever shown as a
/// range, next to the habits score and never instead of it.
class HeartScore {
  const HeartScore._(this.total, this._range, this.measured, this.estimated,
      {required this.urgent});

  final int total;
  final int _range;

  /// Names of the tests that came from the user, and of the estimated ones.
  final List<String> measured;
  final List<String> estimated;

  /// The entered blood pressure is high enough to need care now.
  final bool urgent;

  int get low => (total - _range).clamp(0, 100);
  int get high => (total + _range).clamp(0, 100);

  /// Where the test results live in the user's record.
  static const field = 'heartReadings';

  /// The question about what a doctor has told the user, and its answers. The
  /// first four are what the model knows, in its order.
  static const conditionsField = 'Told by a Doctor';
  static const conditions = [
    'High blood pressure',
    'High cholesterol',
    'Diabetes',
    'Prediabetes',
    'Something else',
  ];

  static Map<String, dynamic> readings(Map<String, dynamic> answers) {
    final saved = answers[field];
    return saved is Map ? Map<String, dynamic>.from(saved) : {};
  }

  /// Null without a habits score, or when something has to be estimated for a
  /// person the model never learned about.
  static HeartScore? from(Map<String, dynamic> answers, {DateTime? now}) {
    final habits = HealthScore.from(answers, now: now);
    if (habits == null) return null;
    final tests = readings(answers);
    double? number(String id) => (tests[id] as num?)?.toDouble();
    final systolic = number('systolic');
    final diastolic = number('diastolic');
    final cholesterol = number('cholesterol');
    final hdl = number('hdl');
    final a1c = number('hba1c');
    final told = answers[conditionsField];
    final diabetes = told is List && told.contains('Diabetes');

    // In the order of heartModel.
    const names = ['blood pressure', 'cholesterol', 'blood sugar'];
    final points = <num?>[
      systolic == null || diastolic == null
          ? null
          : _treated(_pressure(systolic, diastolic),
              tests['pressureMedicine'] == true),
      cholesterol == null || hdl == null
          ? null
          : _treated(_cholesterol(cholesterol - hdl),
              tests['cholesterolMedicine'] == true),
      a1c == null ? null : _sugar(a1c, diabetes || a1c >= 6.5),
    ];

    final missing = [
      for (var i = 0; i < 3; i++)
        if (points[i] == null) i
    ];
    if (missing.isNotEmpty) {
      final age = double.tryParse('${answers['Age']}');
      final sex = answers['Gender'];
      if (told is! List) return null;
      if (age == null || age < 20 || age > 79) return null;
      if (sex != 'Male' && sex != 'Female') return null;
      final metres = double.parse('${answers['Height']}') / 100;
      final guess = estimate(
          age: age,
          male: sex == 'Male',
          bmi: double.parse('${answers['Weight']}') / (metres * metres),
          told: [
            for (final c in conditions.take(4))
              // Diabetes says more, so it wins over prediabetes.
              told.contains(c) && !(c == 'Prediabetes' && diabetes)
          ]);
      for (final i in missing) {
        points[i] = guess[i];
      }
      // Nobody with diabetes scores above 40, whatever their age and BMI say.
      if (a1c == null && diabetes && guess[2] > 40) points[2] = 40;
    }

    final sum = [...habits.parts.map((p) => p.points), ...points.nonNulls]
        .fold<num>(0, (a, b) => a + b);
    var known = 0;
    for (var i = 0; i < 3; i++) {
      if (!missing.contains(i)) known |= 1 << i;
    }
    return HeartScore._(
      (sum / 8).round(),
      heartRange[known],
      [
        for (var i = 0; i < 3; i++)
          if (!missing.contains(i)) names[i]
      ],
      [for (final i in missing) names[i]],
      urgent: (systolic ?? 0) >= 180 || (diastolic ?? 0) >= 120,
    );
  }

  /// The model: estimated points for blood pressure, cholesterol and blood
  /// sugar. Must match features() in ml/train.py.
  static List<double> estimate(
      {required double age,
      required bool male,
      required double bmi,
      required List<bool> told}) {
    final a = age - 50;
    final m = male ? 1.0 : 0.0;
    final b = bmi.clamp(18.5, 50) - 30;
    final inputs = [
      1, a, a * a, m, a * m, b, b * b, //
      for (final t in told) t ? 1 : 0,
    ];
    return [
      for (final row in heartModel)
        [for (var i = 0; i < row.length; i++) row[i] * inputs[i]]
            .reduce((x, y) => x + y)
            .clamp(0, 100)
            .toDouble()
    ];
  }

  // Published points: see the link in health_score.dart.

  static int _treated(int points, bool medicine) =>
      medicine && points > 0 ? points - 20 : points;

  static int _pressure(double systolic, double diastolic) {
    if (systolic >= 160 || diastolic >= 100) return 0;
    if (systolic >= 140 || diastolic >= 90) return 25;
    if (systolic >= 130 || diastolic >= 80) return 50;
    return systolic >= 120 ? 75 : 100;
  }

  static int _cholesterol(double nonHdl) => switch (nonHdl) {
        < 130 => 100,
        < 160 => 60,
        < 190 => 40,
        < 220 => 20,
        _ => 0,
      };

  static int _sugar(double a1c, bool diabetes) => switch (a1c) {
        < 5.7 when !diabetes => 100,
        _ when !diabetes => 60,
        < 7 => 40,
        < 8 => 30,
        < 9 => 20,
        < 10 => 10,
        _ => 0,
      };
}
