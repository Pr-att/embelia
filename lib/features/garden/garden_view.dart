import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:embelia/core/bloom.dart';
import 'package:embelia/features/garden/blossom.dart';
import 'package:embelia/features/garden/garden.dart';
import 'package:embelia/features/garden/garden_scene.dart';
import 'package:embelia/features/garden/guest_book.dart';
import 'package:embelia/features/health/check_ins.dart';
import 'package:embelia/features/health/streak.dart';
import 'package:embelia/features/post/flower_post.dart';

/// The garden tab's layout. Knows nothing about Firebase, so it can be tested.
class GardenView extends StatefulWidget {
  const GardenView(
      {super.key,
      required this.garden,
      this.failed = false,
      required this.now,
      required this.greeted,
      required this.onGreet,
      required this.onCheckIn,
      this.onRemind,
      required this.friends,
      this.postFailed = false,
      required this.onSend,
      required this.onAddFriend});

  /// Null while loading.
  final Garden? garden;

  /// Nothing could be loaded. Home is where to try again.
  final bool failed;
  final DateTime now;

  /// Whether today's guest was said hello to.
  final bool greeted;
  final VoidCallback onGreet;

  /// Goes to home, where the check-in is.
  final VoidCallback onCheckIn;

  /// Turns on the notification for guests. Null when it is on already.
  final VoidCallback? onRemind;

  /// Null while loading.
  final List<Friend>? friends;
  final bool postFailed;
  final ValueChanged<Friend> onSend;
  final VoidCallback onAddFriend;

  @override
  State<GardenView> createState() => _GardenViewState();
}

class _GardenViewState extends State<GardenView> {
  /// The day whose flower was tapped.
  String? _day;

  static const _heading = TextStyle(fontSize: 17, fontWeight: FontWeight.w800);
  static const _body = TextStyle(fontSize: 15, height: 1.4);

  @override
  Widget build(BuildContext context) {
    final side = gutter(context);
    final garden = widget.garden;
    return ListView(
      padding:
          EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 16),
      children: [
        BlockHeader(
          color: Bloom.mint,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Your garden', style: Bloom.title),
              const SizedBox(height: 4),
              Text(
                  garden == null
                      ? (widget.failed ? 'Not loaded' : 'Loading')
                      : switch (garden.days.length) {
                          0 => 'Every check-in grows a flower',
                          1 => '1 flower, and more to come',
                          final n => '$n flowers so far',
                        },
                  style: const TextStyle(
                      fontSize: 15, fontStyle: FontStyle.italic)),
            ]),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(side, 16, side, 0),
          child: widget.failed
              ? Notice("We couldn't load your garden.",
                  action: 'Go to Home', onAction: widget.onCheckIn)
              : garden == null
                  ? const Padding(
                      padding: EdgeInsets.all(36),
                      child: Center(child: FlowerSpinner()))
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                          GardenScene(garden: garden, now: widget.now),
                          const SizedBox(height: 14),
                          Semantics(liveRegion: true, child: _today(garden)),
                          const SizedBox(height: 14),
                          _guests(garden),
                          const SizedBox(height: 12),
                          _post(),
                          if (garden.days.isNotEmpty) ..._flowers(garden),
                        ]),
        ),
      ],
    );
  }

  Widget _today(Garden garden) {
    final (title, text, action, onTap) = !garden.bloomed(widget.now)
        ? (
            'A bud is waiting',
            'Your check-in opens it.',
            'Check in',
            widget.onCheckIn
          )
        : !garden.guestIsHere(widget.now)
            ? (
                "Today's flower is open",
                'Someone will land on it before 7 this evening.',
                'Tell me when',
                widget.onRemind
              )
            : !widget.greeted
                ? (
                    'You have a guest',
                    'Say hello to find out who it is.',
                    'Say hello',
                    () {
                      HapticFeedback.mediumImpact();
                      widget.onGreet();
                    }
                  )
                : (
                    garden.guestOn(garden.days.last).label,
                    garden.guestOn(garden.days.last).fact,
                    '',
                    null
                  );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(title,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 2),
      Text(text, style: _body),
      if (onTap != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: FilledButton(onPressed: onTap, child: Text(action)),
        ),
    ]);
  }

  Widget _card({required Color color, required Widget child}) => Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      decoration:
          BoxDecoration(color: color, borderRadius: BorderRadius.circular(32)),
      child: child);

  Widget _guests(Garden garden) {
    final met = garden.met(widget.now, greeted: widget.greeted);
    // The ones met first, then a few still to come.
    final shown = [
      ...met,
      ...Guest.values.where((g) => !met.contains(g)),
    ].take(4);
    return Material(
      color: Bloom.butter,
      borderRadius: BorderRadius.circular(32),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showGuestBook(context, met),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text(
                    'Guest book, ${met.length} of ${Guest.values.length} met',
                    style: _heading),
              ),
              const Icon(Icons.chevron_right_rounded),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              for (final g in shown)
                Expanded(
                    child: GuestPicture(g, met: met.contains(g), size: 56)),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _post() {
    final friends = widget.friends?.where((f) => f.name != null).toList();
    return _card(
      color: Bloom.sky,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Flower Post', style: _heading),
        const SizedBox(height: 4),
        if (widget.postFailed)
          const Text("We couldn't load it just now.", style: _body)
        else if (friends == null)
          const Text('Loading', style: _body)
        else ...[
          if (friends.isEmpty)
            const Text(
                'Send flowers to family or a friend, and get some back. They '
                'never see your health data.',
                style: _body),
          for (final f in friends) _friend(f),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: widget.onAddFriend,
            style: FilledButton.styleFrom(
                backgroundColor: Colors.white, foregroundColor: Bloom.ink),
            child:
                Text(friends.isEmpty ? 'Add someone' : 'Add or remove someone'),
          ),
        ],
      ]),
    );
  }

  Widget _friend(Friend f) {
    final flower = f.flower;
    final words = MaterialLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(children: [
        SizedBox.square(
          dimension: 60,
          child: flower == null
              ? const Center(
                  child: Icon(Icons.local_florist_outlined, color: Bloom.muted))
              : Blossom(flower.kind, size: 60),
        ),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(f.name!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            Text(
                flower == null
                    ? 'No flower yet'
                    : '${flower.note}, ${dayKey(flower.day) == dayKey(widget.now) ? 'today' : words.formatShortMonthDay(flower.day)}',
                style: const TextStyle(fontSize: 14)),
          ]),
        ),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: () => widget.onSend(f),
          style: FilledButton.styleFrom(
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 18)),
          child: const Text('Send'),
        ),
      ]),
    );
  }

  List<Widget> _flowers(Garden garden) {
    // ponytail: the last 60. Add a page per month if people want the rest.
    final days = garden.days.reversed.take(60).toList();
    final day = days.contains(_day) ? _day! : days.first;
    final c = garden.checkIns.byDay[day]!;
    return [
      const SizedBox(height: 22),
      const Text('Your flowers', style: _heading),
      const SizedBox(height: 4),
      Semantics(
        liveRegion: true,
        child: Text(
            [
              MaterialLocalizations.of(context)
                  .formatMediumDate(DateTime.parse(day)),
              'felt ${moodNames[garden.kindOn(day)].toLowerCase()}',
              if (c.sleep != null)
                'slept ${c.sleep!.toStringAsFixed(1).replaceAll('.0', '')} hours',
              if (c.minutes != null)
                '${c.minutes} active minutes the day before',
            ].join(', '),
            style: _body),
      ),
      const SizedBox(height: 10),
      Wrap(children: [
        for (final d in days)
          Semantics(
            button: true,
            selected: d == day,
            label: MaterialLocalizations.of(context)
                .formatMediumDate(DateTime.parse(d)),
            child: InkResponse(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _day = d);
              },
              radius: 26,
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: d == day ? Bloom.mist : null),
                child: Center(
                  child: Blossom(garden.kindOn(d),
                      size: 40, variant: int.parse(d.substring(8))),
                ),
              ),
            ),
          ),
      ]),
    ];
  }
}
