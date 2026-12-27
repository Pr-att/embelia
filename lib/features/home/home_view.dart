import 'package:flutter/material.dart';

import 'package:embelia/core/bloom.dart';
import 'package:embelia/features/cases/case_card.dart';
import 'package:embelia/features/cases/cases.dart';
import 'package:embelia/features/garden/blossom.dart';
import 'package:embelia/features/garden/garden.dart';
import 'package:embelia/features/health/check_in_card.dart';
import 'package:embelia/features/health/check_ins.dart';
import 'package:embelia/features/user/user_cubit.dart';

/// The home tab's layout. Knows nothing about Firebase, so it can be tested.
class HomeView extends StatelessWidget {
  const HomeView(
      {super.key,
      required this.name,
      required this.data,
      required this.garden,
      this.guests = 0,
      this.guestWaiting = false,
      required this.failed,
      required this.onRetry,
      required this.onGarden,
      required this.onProfile,
      required this.onScore,
      this.opening = false,
      required this.onCheckIn,
      this.measured,
      this.onConnectHealth,
      required this.onProgress,
      this.onRemind,
      required this.onClue,
      required this.onCase,
      required this.onRestartCase});

  final String name;
  final UserLoaded? data;

  /// Null while loading.
  final Garden? garden;

  /// How many different guests came so far.
  final int guests;

  /// Whether today's guest is there and wasn't said hello to.
  final bool guestWaiting;
  final bool failed;
  final VoidCallback onRetry;
  final VoidCallback onGarden;
  final VoidCallback onProfile;

  /// Explains the score, or asks the questions it needs.
  final VoidCallback onScore;

  /// [onScore] is waiting for the server.
  final bool opening;
  final Future<void> Function(CheckIn, {required CheckIn typed}) onCheckIn;

  /// Today's sleep and activity from the phone's health app.
  final CheckIn? measured;

  /// Connects the phone's health app. Null when it is on already, or not on this phone.
  final VoidCallback? onConnectHealth;

  final VoidCallback onProgress;

  /// Turns on the morning reminder. Null when it is on already.
  final VoidCallback? onRemind;

  /// Answers today's question of the open case.
  final ValueChanged<bool> onClue;
  final ValueChanged<Mystery?> onCase;
  final VoidCallback onRestartCase;

  @override
  Widget build(BuildContext context) {
    final side = gutter(context);
    return ListView(
      padding:
          EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 16),
      children: [
        _header(context),
        Padding(
          padding: EdgeInsets.fromLTRB(side, 16, side, 0),
          child: Column(children: [
            if (data case final data?) ...[
              CheckInCard(
                  checkIns: data.checkIns,
                  onSave: onCheckIn,
                  measured: measured,
                  onConnect: onConnectHealth,
                  onProgress: onProgress,
                  onRemind: onRemind),
              if (garden?.bloomed(DateTime.now()) ?? false) ...[
                const SizedBox(height: 12),
                _GardenRow(
                    kind: garden!.kindOn(garden!.days.last),
                    guestWaiting: guestWaiting,
                    onTap: onGarden),
              ],
              const SizedBox(height: 12),
              CaseCard(
                  cases: data.cases,
                  checkIns: data.checkIns,
                  onClue: onClue,
                  onOpen: onCase,
                  onRestart: onRestartCase),
            ] else if (!failed)
              const Padding(
                  padding: EdgeInsets.all(36),
                  child: Center(child: FlowerSpinner())),
            if (failed)
              Notice("We couldn't load your data. Check your connection.",
                  action: 'Try again', onAction: onRetry),
          ]),
        ),
      ],
    );
  }

  Widget _header(BuildContext context) {
    final data = this.data;
    final score = data?.health?.total;
    final flowers = garden?.days.length;
    return BlockHeader(
      color: Bloom.sky,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('Hey $name',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Bloom.title),
          ),
          IconButton(
            tooltip: 'Profile and settings',
            onPressed: onProfile,
            icon: const Icon(Icons.person_outline_rounded),
            style: IconButton.styleFrom(
                fixedSize: const Size(48, 48),
                backgroundColor: Colors.white,
                foregroundColor: Bloom.ink),
          ),
        ]),
        const SizedBox(height: 14),
        LayoutBuilder(builder: (context, box) {
          final size = (box.maxWidth * 0.68).clamp(0.0, 280.0);
          return Row(children: [
            Semantics(
              label: score != null
                  ? 'Health score $score out of 100'
                  : data == null
                      ? 'Health score loading'
                      : 'No health score yet',
              excludeSemantics: true,
              child: Flower(
                size: size,
                petals: (score ?? 0) / 10,
                centre: (v) => Text(
                    score != null
                        ? '${(v * 10).round()}'
                        : data == null
                            ? ''
                            : '?',
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                        fontSize: size * 0.15,
                        height: 1,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1)),
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Stat('Streak', data?.streak,
                      unit: data?.streak == 1 ? ' day' : ' days',
                      note: data == null ? '' : 'Best ${data.longestStreak}'),
                  const SizedBox(height: 10),
                  _Stat('Flowers', flowers, note: 'One per check-in'),
                  const SizedBox(height: 10),
                  _Stat('Guests', garden == null ? null : guests,
                      note: 'of ${Guest.values.length} met'),
                ],
              ),
            ),
          ]);
        }),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Row(children: [
            Expanded(
              child: Text(
                score != null
                    ? 'Health score, from your habits'
                    : data != null
                        ? 'Answer a few new questions to get your health score'
                        : failed
                            ? "Couldn't check in just now"
                            : 'Checking in on your day',
                style:
                    const TextStyle(fontSize: 15, fontStyle: FontStyle.italic),
              ),
            ),
            if (data != null)
              TextButton(
                  onPressed: opening ? null : onScore,
                  child: Text(opening
                      ? 'Loading'
                      : score != null
                          ? 'See why'
                          : 'Answer')),
          ]),
        ),
        const SizedBox(height: 8),
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, {this.unit = '', this.note});
  final String label;

  /// Null while loading, shown as a dash.
  final int? value;
  final String unit;
  final String? note;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label,
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: (value ?? 0).toDouble()),
              duration: reduceMotion(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => Text(
                  value == null ? '–' : '${v.round()}$unit',
                  style: const TextStyle(
                      fontSize: 23, height: 1.2, fontWeight: FontWeight.w800)),
            ),
            if (note != null)
              Text(note!,
                  style: const TextStyle(fontSize: 13, color: Bloom.muted)),
          ]),
        ),
      );
}

/// Leads to the garden once today's flower is open.
class _GardenRow extends StatelessWidget {
  const _GardenRow(
      {required this.kind, required this.guestWaiting, required this.onTap});
  final int kind;
  final bool guestWaiting;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Bloom.sky,
        borderRadius: BorderRadius.circular(32),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
            child: Row(children: [
              Blossom(kind, size: 52, variant: DateTime.now().day),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                    guestWaiting
                        ? 'Someone landed on your flower'
                        : "Today's flower is open",
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w800)),
              ),
              const Icon(Icons.chevron_right_rounded),
            ]),
          ),
        ),
      );
}
