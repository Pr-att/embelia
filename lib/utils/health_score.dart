/// On-device reimplementation of the health-score model that previously ran as
/// a Flask + scikit-learn service on AWS (see `Health/app.py`, `Health/main.py`).
///
/// The original RandomForestRegressor was trained only to approximate a
/// deterministic weighted-sum formula. That formula reproduces every one of the
/// 15,000 training scores with zero error, so we compute it directly here — no
/// server, no model file, no network. Fully offline and instant.
class HealthScore {
  HealthScore._();

  // Min/max of the raw weighted sum across the original 15k-row training set,
  // used to scale the result into 0–100 (matches Health/app.py exactly).
  static const double _rawMin = -1.507256477198491;
  static const double _rawMax = 0.7625295526902962;

  // Per-feature weights, copied verbatim from Health/app.py. Categorical keys
  // are `<Question>_<Answer>`; any answer not present here contributes 0.
  static const Map<String, double> _weights = {
    'Age': -0.1,
    'BMI': -0.1,
    'Avg. Hours of Sleep': 0.2,
    'Physical Activity Hours': 0.2,
    'Medical Conditions': -0.2,
    'Allergies': -0.05,
    'Screen Time': -0.1,
    'Diet_Vegan': 0.05,
    'Diet_Vegetarian': 0.05,
    'Exercise Routine_Irregular': -0.05,
    'Exercise Routine_Regular': 0.2,
    'Exercise Routine_Sedentary': -0.2,
    'Smoking Habits_Smoker': -0.2,
    'Smoking Habits_Non-Smoker': 0.1,
    'Alcohol Consumption_Low': 0.05,
    'Alcohol Consumption_Non-Drinker': 0.05,
    'Recreational Drug Use_Recreational': -0.1,
    'Recreational Drug Use_Yes': -0.2,
    'Stress Management_Good': 0.2,
    'Stress Management_Poor': -0.2,
    'Mental Health History_Depression': -0.2,
    'Mental Health History_History': -0.1,
    'Mental Health History_Stable': 0.1,
    'Family History_No': 0.05,
    'Family History_Yes': -0.05,
    'Sleep Schedule_Irregular': -0.1,
    'Sleep Schedule_Night Owl': -0.05,
    'Sleep Schedule_Regular': 0.1,
    'Occupation_Healthcare Professional': -0.1,
    'Occupation_Manual Labor': -0.05,
    'Occupation_Student': -0.05,
  };

  static double _num(dynamic v) => double.tryParse('$v') ?? 0.0;

  /// Min-max normalize [v] into [0, 1] (clamped), matching app.py's scaler.
  static double _norm(double v, double min, double max) =>
      ((v - min) / (max - min)).clamp(0.0, 1.0);

  static double _w(String key) => _weights[key] ?? 0.0;

  /// Computes a 0–100 health score from the questionnaire answers in [data]
  /// (the same map the questionnaire collects, e.g. {"Age": "20", ...}).
  static double calculate(Map<String, dynamic> data) {
    final height = _num(data['Height']);
    final weight = _num(data['Weight']);
    final bmi =
        height > 0 ? weight / ((height / 100) * (height / 100)) : 0.0;

    var raw = 0.0;
    // Normalized numeric features.
    raw += _norm(_num(data['Age']), 18, 80) * _w('Age');
    raw += _norm(bmi, 10, 76.530612244898) * _w('BMI');
    raw += _norm(_num(data['Avg. Hours of Sleep']), 4, 12) *
        _w('Avg. Hours of Sleep');
    raw += _norm(_num(data['Physical Activity Hours']), 0, 5) *
        _w('Physical Activity Hours');
    raw += _norm(_num(data['Screen Time']), 1, 10) * _w('Screen Time');

    // Binary features (Yes/No).
    raw += (data['Medical Conditions'] == 'Yes' ? 1.0 : 0.0) *
        _w('Medical Conditions');
    raw += (data['Allergies'] == 'Yes' ? 1.0 : 0.0) * _w('Allergies');

    // One-hot categorical features.
    for (final q in const [
      'Diet',
      'Exercise Routine',
      'Smoking Habits',
      'Alcohol Consumption',
      'Recreational Drug Use',
      'Stress Management',
      'Mental Health History',
      'Family History',
      'Sleep Schedule',
      'Occupation',
    ]) {
      final answer = data[q];
      if (answer is String) raw += _w('${q}_$answer');
    }

    final score = (raw - _rawMin) / (_rawMax - _rawMin) * 100;
    return score.clamp(0.0, 100.0);
  }
}
