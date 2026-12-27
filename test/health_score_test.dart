import 'package:embelia/features/health/health_score.dart';
import 'package:flutter_test/flutter_test.dart';

const healthy = <String, dynamic>{
  'Avg. Hours of Sleep': '8',
  'Weekly Activity Minutes': '150',
  'Fruit and Vegetables': '5',
  'Smoking Habits': 'Never smoked',
  'Height': '170',
  'Weight': '65',
};

void main() {
  int total([Map<String, dynamic> change = const {}]) =>
      HealthScore.from({...healthy, ...change})!.total;
  int points(String part, Map<String, dynamic> change) =>
      HealthScore.from({...healthy, ...change})!
          .parts
          .firstWhere((p) => p.name == part)
          .points;

  test('published bands, at their edges', () {
    int sleep(String h) => points('Sleep', {'Avg. Hours of Sleep': h});
    expect([
      for (final h in ['3.5', '4', '5', '6', '7', '8.5', '9', '10']) sleep(h)
    ], [
      0,
      20,
      40,
      70,
      100,
      100,
      90,
      40
    ]);
    int active(String m) => points('Activity', {'Weekly Activity Minutes': m});
    expect([
      for (final m in ['0', '15', '30', '60', '90', '120', '150']) active(m)
    ], [
      0,
      20,
      40,
      60,
      80,
      90,
      100
    ]);
    // At 200 cm, BMI is weight / 4.
    int weight(String kg) => points('Weight', {'Height': '200', 'Weight': kg});
    expect([
      for (final kg in [
        '60',
        '66',
        '72',
        '74',
        '99',
        '100',
        '120',
        '140',
        '160'
      ])
        weight(kg)
    ], [
      0,
      30,
      70,
      100,
      100,
      70,
      30,
      15,
      0
    ]);
  });

  test('real risks cost points', () {
    expect(total(), 100);
    expect(total({'Avg. Hours of Sleep': '4'}), lessThan(90));
    expect(total({'Weight': '40'}), 80); // BMI 13.8
    expect(total({'Smoking Habits': 'I smoke'}), 80);
  });

  test('things nobody chooses never change the score', () {
    expect(
        total({
          'Age': '80',
          'Medical Conditions': 'Yes',
          'Mental Health History': 'Depression',
          'Family History': 'Yes',
          'Occupation': 'Healthcare Professional',
        }),
        100);
  });

  test('no score without the answers it needs', () {
    for (final id in healthy.keys) {
      expect(HealthScore.from({...healthy}..remove(id)), isNull, reason: id);
    }
    // A profile from the old questionnaire.
    expect(
        HealthScore.from({...healthy, 'Smoking Habits': 'Non-Smoker'}), isNull);
  });
}
