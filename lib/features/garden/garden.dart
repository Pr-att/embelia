import 'package:embelia/features/health/check_ins.dart';
import 'package:embelia/features/health/streak.dart';

enum Season {
  monsoon('Comes in the monsoon', [6, 7, 8, 9]),
  winter('Comes in winter', [11, 12, 1, 2]);

  const Season(this.hint, this.months);
  final String hint;
  final List<int> months;
}

/// Who may visit the garden. Pictures are drawn in `art/guests.html`.
// Guests are worked out from the date, not stored. One added later needs the day
// it was added, and must not come before it, or it would change past visits.
enum Guest {
  bee('Honey bee', 'One bee can visit thousands of flowers in a day.'),
  ladybird('Ladybird', 'Its bright red warns birds that it tastes bad.'),
  mormon('Blue Mormon',
      'One of India\'s largest butterflies, and the state butterfly of Maharashtra.'),
  jezebel('Common Jezebel',
      'This butterfly shows its brightest colours on the underside of its wings.'),
  dragonfly('Dragonfly', 'It can fly backwards and stop in mid-air.'),
  moth('Moth', 'Moths visit flowers at night, while bees sleep.'),
  snail('Snail', 'It carries its house along and is never in a hurry.'),
  caterpillar('Caterpillar', 'It eats, sleeps, and turns into a butterfly.'),
  grasshopper('Grasshopper', 'It has ears on its belly.'),
  sunbird('Purple sunbird', 'It drinks nectar with its long, curved beak.'),
  sparrow('House sparrow', 'It takes dust baths to keep its feathers clean.'),
  parakeet('Rose-ringed parakeet', 'Only the males wear the ring.'),
  kingfisher('Kingfisher', 'It dives beak first to catch its food.'),
  squirrel('Palm squirrel', 'It wears three pale stripes on its back.'),
  tortoise('Star tortoise', 'The stars on its shell help it hide in dry grass.',
      rare: true),
  firefly('Firefly', 'Its light gives off almost no heat.',
      season: Season.monsoon),
  frog('Bullfrog', 'The males turn bright yellow when the rains begin.',
      season: Season.monsoon),
  mite('Red velvet mite', 'It comes out of the soil after the first rains.',
      season: Season.monsoon),
  flamingo('Flamingo', 'Its food turns it pink.', season: Season.winter),
  peacock(
      'Peacock', 'India\'s national bird drops its long feathers every year.',
      rare: true);

  const Guest(this.label, this.fact, {this.season, this.rare = false});
  final String label;
  final String fact;
  final Season? season;

  /// Comes about a quarter as often as the others.
  final bool rare;

  String get picture => 'assets/guests/$name.png';

  /// What is said about it before it came.
  String get hint => season?.hint ?? (rare ? 'A rare guest' : 'Not met yet');
}

/// One flower for every check-in, and one guest for every flower.
///
/// Nothing here depends on how good a day was: the mood picks the kind of
/// flower, never its size, and guests come by the date alone. Days missed leave
/// no gap.
class Garden {
  Garden(this.checkIns, {required this.owner})
      : days = [
          for (final MapEntry(:key, :value) in checkIns.byDay.entries)
            if (value.mood != null) key
        ]..sort();

  final CheckIns checkIns;

  /// Gives everyone other guests.
  final String owner;

  /// The days with a flower, oldest first.
  final List<String> days;

  bool bloomed(DateTime now) => days.isNotEmpty && days.last == dayKey(now);

  /// Which of the flowers grew on [day], from 0 to 4.
  int kindOn(String day) => (checkIns.byDay[day]!.mood! - 1).clamp(0, 4);

  Guest guestOn(String day) {
    final month = int.parse(day.substring(5, 7));
    final pool = [
      for (final g in Guest.values)
        if (g.season?.months.contains(month) ?? true)
          for (var i = 0; i < (g.rare ? 1 : 4); i++) g
    ];
    return pool[_random('guest $owner $day') % pool.length];
  }

  /// When the guest of [now]'s day lands: some time between 4 and 7 pm, or with
  /// the very first flower.
  DateTime arrival(DateTime now) => days.isEmpty || days.first == dayKey(now)
      ? DateTime(now.year, now.month, now.day)
      : DateTime(now.year, now.month, now.day, 16,
          _random('time $owner ${dayKey(now)}') % 180);

  bool guestIsHere(DateTime now) => bloomed(now) && !now.isBefore(arrival(now));

  /// Everyone who came. Today's guest counts once it was [greeted], and earlier
  /// ones either way: nobody is lost for not looking.
  Set<Guest> met(DateTime now, {required bool greeted}) => {
        for (final day in days)
          if (day != dayKey(now) || (greeted && guestIsHere(now))) guestOn(day)
      };

  /// The same number for the same [text] on every phone, which `hashCode`
  /// doesn't promise. FNV-1a, then mixed so that similar days differ.
  static int _random(String text) {
    var h = 0x811c9dc5;
    for (final c in text.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0xffffffff;
    }
    h = ((h ^ (h >> 16)) * 0x45d9f3b) & 0xffffffff;
    h = ((h ^ (h >> 16)) * 0x45d9f3b) & 0xffffffff;
    return h ^ (h >> 16);
  }
}
