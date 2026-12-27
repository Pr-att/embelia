import 'package:embelia/features/health/heart_score.dart';
import 'package:flutter_test/flutter_test.dart';

import 'health_score_test.dart' show healthy;
import 'heart_model_cases.dart';

/// Someone with full habit points, so only the three tests move the score.
const person = <String, dynamic>{
  ...healthy,
  'Age': '45',
  'Gender': 'Female',
  HeartScore.conditionsField: <String>[],
};

const _good = {'systolic': 115, 'diastolic': 75, 'cholesterol': 170, 'hdl': 50};

void main() {
  HeartScore? score(Map<String, dynamic> tests,
          [Map<String, dynamic> change = const {}]) =>
      HeartScore.from({...person, ...change, HeartScore.field: tests});

  /// The points behind one test, with the other two at 100.
  int points(Map<String, dynamic> tests, [List<String> told = const []]) =>
      score({..._good, 'hba1c': 5, ...tests},
                  {HeartScore.conditionsField: told})!
              .total *
          8 -
      700;

  test('the Dart model gives the same answers as the Python one', () {
    for (final c in heartModelCases) {
      final got = HeartScore.estimate(
          age: c.age.toDouble(),
          male: c.male,
          bmi: c.bmi.toDouble(),
          told: c.told);
      for (var i = 0; i < 3; i++) {
        expect(got[i], closeTo(c.points[i], 0.01), reason: '$c');
      }
    }
  });

  test('test results use the published points', () {
    void check(Map<String, dynamic> tests, int expected) =>
        // The total is rounded, so points come back to within 4.
        expect(points(tests), closeTo(expected, 4), reason: '$tests');
    check({'systolic': 119, 'diastolic': 79}, 100);
    check({'systolic': 120, 'diastolic': 79}, 75);
    check({'systolic': 118, 'diastolic': 80}, 50);
    check({'systolic': 140, 'diastolic': 70}, 25);
    check({'systolic': 118, 'diastolic': 100}, 0);
    check({'pressureMedicine': true}, 80);
    check({'cholesterol': 180}, 60); // Non-HDL 130.
    check({'cholesterol': 270}, 0);
    check({'cholesterol': 270, 'cholesterolMedicine': true}, 0);
    check({'hba1c': 5.7}, 60);
    check({'hba1c': 6.5}, 40);
    expect(points({}, ['Diabetes']), closeTo(40, 4));
    check({'hba1c': 10}, 0);
  });

  test('real results narrow the range until nothing is estimated', () {
    int width(HeartScore s) => s.high - s.low;
    final none = score({})!;
    final some = score(_good)!;
    final all = score({..._good, 'hba1c': 5})!;
    expect(none.measured, isEmpty);
    expect(some.estimated, ['blood sugar']);
    expect(width(some), lessThan(width(none)));
    expect([all.low, all.high, all.estimated], [100, 100, isEmpty]);
  });

  test('it never guesses for people the model does not cover', () {
    for (final change in [
      {'Age': '19'},
      {'Age': '80'},
      {'Age': null},
      {'Gender': null},
      // A profile from before the question.
      {HeartScore.conditionsField: null},
    ]) {
      expect(score(_good, change), isNull, reason: '$change');
      expect(score({..._good, 'hba1c': 5}, change), isNotNull);
    }
    expect(HeartScore.from(const {'Age': '45', 'Gender': 'Male'}), isNull);
  });

  test('what a doctor said lowers the estimate', () {
    int told(List<String> c) =>
        score({}, {HeartScore.conditionsField: c})!.total;
    for (final c in HeartScore.conditions.take(4)) {
      expect(told([c]), lessThan(told([])), reason: c);
    }
    expect(told(['Something else']), told([]));
    expect(told(['Diabetes', 'Prediabetes']), told(['Diabetes']));
  });

  test('very high pressure is not glossed over', () {
    expect(score({'systolic': 180, 'diastolic': 90})!.urgent, isTrue);
    expect(score({'systolic': 150, 'diastolic': 120})!.urgent, isTrue);
    expect(score(_good)!.urgent, isFalse);
  });
}
