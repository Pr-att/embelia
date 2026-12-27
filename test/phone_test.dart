import 'package:embelia/features/health/phone_health.dart';
import 'package:embelia/features/reminders/reminder_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test("the phone's health app is asked about the right hours", () {
    final t = PhoneHealth.times(DateTime(2026, 3, 1))
        .map((ms) => DateTime.fromMillisecondsSinceEpoch(ms.toInt()))
        .toList();
    expect(t, [
      DateTime(2026, 2, 28, 18),
      DateTime(2026, 3, 1, 14),
      DateTime(2026, 2, 28),
      DateTime(2026, 3, 1),
    ]);
  });

  test('what the phone says is rounded, and nothing stays nothing', () {
    expect(PhoneHealth.fromPhone(const {}), isNull);
    expect(PhoneHealth.fromPhone(const {'sleep': 7.26, 'minutes': 0}),
        (sleep: 7.3, minutes: 0, mood: null));
    expect(PhoneHealth.fromPhone(const {'minutes': 29.6}),
        (sleep: null, minutes: 30, mood: null));
  });

  test('reminders are always in the future and never at night', () {
    final now = DateTime(2026, 3, 2, 9);
    for (final r in Reminder.values) {
      for (final h in r.hours) {
        expect(h, inInclusiveRange(9, 21));
        final at = ReminderService.next(h, now);
        expect(at.isAfter(now), isTrue);
        expect(at.hour, h);
        expect(at.difference(now).inHours, lessThanOrEqualTo(24));
      }
    }
  });
}
