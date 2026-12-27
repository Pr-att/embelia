import 'package:embelia/features/account/auth_service.dart';
import 'package:embelia/features/garden/garden.dart';
import 'package:embelia/features/health/check_ins.dart';
import 'package:embelia/features/health/streak.dart';
import 'package:embelia/features/post/flower_post.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';

class _Auth implements AuthService {
  _Auth(this.name);
  @override
  final String name;
  @override
  String get displayName => name.split('@').first;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Garden garden(Map<String, int?> moods, {String owner = 'a@example.com'}) =>
    Garden(
        CheckIns({
          for (final MapEntry(:key, :value) in moods.entries)
            key: (sleep: 7, minutes: 30, mood: value)
        }),
        owner: owner);

/// The first check-in and [count] days after it, all with the same mood.
Map<String, int?> days(int count, {int mood = 3}) =>
    {for (var i = 0; i < count; i++) dayKey(DateTime(2026, 1, 1 + i)): mood};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('only own check-ins grow flowers, and gaps leave no hole', () {
    final g = garden({'2026-03-05': 5, '2026-03-01': 1, '2026-03-03': null});
    expect(g.days, ['2026-03-01', '2026-03-05']);
    expect(g.kindOn('2026-03-01'), 0);
    expect(g.kindOn('2026-03-05'), 4);
  });

  test('the first guest comes at once, later ones between 4 and 7 pm', () {
    final first = garden({'2026-03-05': 3});
    expect(first.guestIsHere(DateTime(2026, 3, 5, 8)), true);
    final g = garden(days(365));
    for (var i = 1; i < 365; i++) {
      final at = g.arrival(DateTime(2026, 1, 1 + i, 8));
      expect(at.hour, inInclusiveRange(16, 18));
      expect(dayKey(at), dayKey(DateTime(2026, 1, 1 + i)));
    }
    final last = DateTime(2026, 12, 31);
    expect(g.guestIsHere(last.add(const Duration(hours: 9))), false);
    expect(g.guestIsHere(last.add(const Duration(hours: 19))), true);
    // Without a check-in nobody comes.
    expect(g.guestIsHere(DateTime(2027, 1, 1, 20)), false);
  });

  test('a rough day gets the same guest as a great one', () {
    final rough = garden(days(365, mood: 1));
    final great = garden(days(365, mood: 5));
    expect([for (final d in rough.days) rough.guestOn(d)],
        [for (final d in great.days) great.guestOn(d)]);
  });

  test('guests keep to their season, everyone comes in a year', () {
    for (final owner in ['a@example.com', 'b@example.com', 'c@example.com']) {
      final g = garden(days(365), owner: owner);
      final visits = <Guest, int>{};
      for (final day in g.days) {
        final guest = g.guestOn(day);
        visits[guest] = (visits[guest] ?? 0) + 1;
        if (guest.season case final season?) {
          expect(season.months, contains(int.parse(day.substring(5, 7))));
        }
      }
      expect(visits.keys.toSet(), Guest.values.toSet());
      expect(visits[Guest.peacock], lessThan(visits[Guest.bee]!));
      // The first week should not feel like the same day again and again.
      expect(g.met(DateTime(2026, 1, 8), greeted: false).length,
          greaterThanOrEqualTo(4));
    }
    final a = garden(days(60)), b = garden(days(60), owner: 'b@example.com');
    expect([for (final d in a.days) a.guestOn(d)],
        isNot([for (final d in b.days) b.guestOn(d)]));
  });

  test('visits never change between versions', () {
    // If this fails, everyone's guest book has changed.
    final g = garden(days(8));
    expect([for (final d in g.days) g.guestOn(d).name], _firstWeek);
  });

  test("today's guest counts once greeted, a missed one the day after", () {
    final g = garden({'2026-03-04': 3, '2026-03-05': 3});
    final evening = DateTime(2026, 3, 5, 20);
    final before = g.met(evening, greeted: false);
    expect(before, {g.guestOn('2026-03-04')});
    expect(g.met(evening, greeted: true),
        {g.guestOn('2026-03-04'), g.guestOn('2026-03-05')});
    expect(g.met(DateTime(2026, 3, 6), greeted: false),
        {g.guestOn('2026-03-04'), g.guestOn('2026-03-05')});
  });

  test('every guest has a picture', () async {
    for (final g in Guest.values) {
      expect((await rootBundle.load(g.picture)).lengthInBytes, greaterThan(500),
          reason: g.name);
    }
  });

  test('a pair is read from either side, and damaged flowers are left out', () {
    final pair = {
      'members': ['me', 'you'],
      'names': {'me': 'Alex', 'you': 'Sam'},
      'flowers': {
        'you': {'kind': 9, 'note': 1, 'day': '2026-03-05'},
        'me': {'kind': 'x'},
      },
    };
    final sam = FlowerPost.friendFrom('CODE', pair, me: 'me');
    expect(sam.name, 'Sam');
    expect(
        sam.flower, (kind: 4, note: 'Good morning', day: DateTime(2026, 3, 5)));
    expect(FlowerPost.friendFrom('CODE', pair, me: 'you').flower, isNull);
    final open = FlowerPost.friendFrom(
        'CODE',
        {
          'members': ['me'],
          'names': {'me': 'Alex'}
        },
        me: 'me');
    expect(open.name, isNull);
  });

  test('friends never get a piece of the email address', () {
    expect(FlowerPost(_Auth('Alex')).name, 'Alex');
    expect(FlowerPost(_Auth('alex.doe1985@example.com')).name, 'A friend');
    expect(FlowerPost(_Auth('')).name, 'A friend');
  });
}

const _firstWeek = [
  'moth',
  'grasshopper',
  'jezebel',
  'parakeet',
  'mormon',
  'dragonfly',
  'caterpillar',
  'mormon'
];
