import 'package:embelia/features/help/faq_search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('returns the matching answer for an exact dataset question', () async {
    final answer = await FaqSearch.instance
        .answer('What does it mean to have a mental illness?');
    expect(answer.toLowerCase(), contains('mental illnesses are health'));
  });

  test('keyword query returns a (non-fallback) answer', () async {
    final answer = await FaqSearch.instance.answer('what is depression');
    expect(answer, isNotEmpty);
    expect(answer, isNot(equals(FaqSearch.fallback)));
  });

  test('unrelated query returns the fallback', () async {
    final answer =
        await FaqSearch.instance.answer('zxqw pizza lamborghini spaceship');
    expect(answer, equals(FaqSearch.fallback));
  });
}
