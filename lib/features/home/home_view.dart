import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:embelia/features/user/user_cubit.dart';
import 'package:embelia/features/user/user_repository.dart';
import 'package:embelia/core/bloom.dart';
import 'package:embelia/features/health/check_ins.dart';
import 'package:embelia/features/tasks/score_engine.dart';
import 'package:embelia/features/health/check_in_card.dart';

/// The home tab's layout. Knows nothing about Firebase, so it can be tested.
class HomeView extends StatefulWidget {
  const HomeView(
      {super.key,
      required this.name,
      required this.data,
      required this.tasks,
      required this.recommended,
      required this.failed,
      required this.onRetry,
      required this.onComplete,
      required this.onAddRecommended,
      required this.onAddTask,
      required this.onProfile,
      required this.onScore,
      this.opening = false,
      required this.onCheckIn,
      this.measured,
      this.onConnectHealth,
      required this.onSaveStreak,
      required this.onProgress,
      this.onRemind});

  final String name;
  final UserLoaded? data;
  final List<TaskRecord>? tasks;
  final List<Recommendation>? recommended;
  final bool failed;
  final VoidCallback onRetry;
  final Future<void> Function(String id) onComplete;
  final Future<void> Function(Recommendation) onAddRecommended;
  final VoidCallback onAddTask;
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

  /// Spends coins on the streak that just ended.
  final VoidCallback onSaveStreak;
  final VoidCallback onProgress;

  /// Turns on the morning reminder. Null when it is on already.
  final VoidCallback? onRemind;

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final side = gutter(context);
    return CustomScrollView(slivers: [
      SliverToBoxAdapter(child: _header()),
      if (widget.data case final data?)
        SliverPadding(
          padding: EdgeInsets.fromLTRB(side, 16, side, 0),
          sliver: SliverToBoxAdapter(
            child: Column(children: [
              if (data.lostStreak > 0)
                _Pill(
                  color: Bloom.mint,
                  leading: const SizedBox(width: 4),
                  title: 'Save your ${data.lostStreak}-day streak?',
                  detail: Text('Uses ${ScoreEngine.streakCost} of your '
                      '${data.prizeMoney} coins'),
                  trailing: FilledButton(
                    onPressed: widget.onSaveStreak,
                    style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        backgroundColor: Colors.white,
                        foregroundColor: Bloom.ink),
                    child: const Text('Save'),
                  ),
                ),
              CheckInCard(
                  checkIns: data.checkIns,
                  onSave: widget.onCheckIn,
                  measured: widget.measured,
                  onConnect: widget.onConnectHealth,
                  onProgress: widget.onProgress,
                  onRemind: widget.onRemind),
            ]),
          ),
        ),
      SliverPadding(
        padding: EdgeInsets.fromLTRB(side, 16, side, 12),
        sliver: SliverToBoxAdapter(
          child: BloomTabs(
            labels: const ['Active', 'Recommended', 'History'],
            index: _tab,
            onChanged: (i) => setState(() => _tab = i),
          ),
        ),
      ),
      SliverPadding(
        padding: EdgeInsets.fromLTRB(
            side, 0, side, MediaQuery.paddingOf(context).bottom + 16),
        sliver: _list(),
      ),
    ]);
  }

  Widget _header() {
    final data = widget.data;
    final score = data?.health?.total;
    final xp = data?.xp;
    final level = xp == null ? null : ScoreEngine.levelForXp(xp);
    return BlockHeader(
      color: Bloom.sky,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('Hey ${widget.name}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Bloom.title),
          ),
          IconButton(
            tooltip: 'Profile and settings',
            onPressed: widget.onProfile,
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
                  const Text('Effort',
                      style:
                          TextStyle(fontSize: 15, fontStyle: FontStyle.italic)),
                  const SizedBox(height: 8),
                  _Stat('Streak', data?.streak,
                      unit: data?.streak == 1 ? ' day' : ' days',
                      note: data == null ? '' : 'Best ${data.longestStreak}'),
                  const SizedBox(height: 8),
                  _Stat('Coins', data?.prizeMoney,
                      note: '${ScoreEngine.streakCost} save a streak'),
                  const SizedBox(height: 8),
                  _Stat('Level', level,
                      note: xp == null || level == null
                          ? ''
                          : '${ScoreEngine.xpForLevel(level + 1) - xp} XP to go'),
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
                        : widget.failed
                            ? "Couldn't check in just now"
                            : 'Checking in on your day',
                style:
                    const TextStyle(fontSize: 15, fontStyle: FontStyle.italic),
              ),
            ),
            if (data != null)
              TextButton(
                  onPressed: widget.opening ? null : widget.onScore,
                  child: Text(widget.opening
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

  Widget _list() {
    if (widget.failed) {
      return SliverToBoxAdapter(
        child: Notice("We couldn't load your data. Check your connection.",
            action: 'Try again', onAction: widget.onRetry),
      );
    }
    final tasks = widget.tasks;
    final recommended = widget.recommended;
    if (tasks == null || (_tab == 1 && recommended == null)) {
      return const SliverToBoxAdapter(
        child: Padding(
            padding: EdgeInsets.all(36), child: Center(child: FlowerSpinner())),
      );
    }
    switch (_tab) {
      case 0:
        // Colours follow creation order, so completing a task never recolours
        // the ones left.
        final byAge = [...tasks]
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
        final colors = {
          for (final (i, t) in byAge.indexed)
            t.id: Bloom.blocks[i % Bloom.blocks.length]
        };
        final active = tasks
            .where((t) => t.status == TaskStatus.active)
            .toList()
          ..sort((a, b) => a.dueAt.compareTo(b.dueAt));
        if (active.isEmpty) {
          return SliverToBoxAdapter(
            child: Notice('Nothing to do right now.',
                action: 'Add a task', onAction: widget.onAddTask),
          );
        }
        return _rows(
          active.length,
          key: 'active',
          ids: [for (final t in active) t.id],
          (i) => TaskRow(
            task: active[i],
            color: colors[active[i].id]!,
            onComplete: () => widget.onComplete(active[i].id!),
          ),
        );
      case 1:
        if (recommended!.isEmpty) {
          return const SliverToBoxAdapter(
              child: Notice('No recommendations yet.'));
        }
        return _rows(
          recommended.length,
          key: 'recommended',
          (i) => _RecommendedRow(
            item: recommended[i],
            color: Bloom.blocks[i % Bloom.blocks.length],
            onAdd: () => widget.onAddRecommended(recommended[i]),
          ),
        );
      default:
        final done = tasks.where((t) => t.status != TaskStatus.active).toList()
          ..sort((a, b) =>
              (b.completedAt ?? b.dueAt).compareTo(a.completedAt ?? a.dueAt));
        if (done.isEmpty) {
          return const SliverToBoxAdapter(
              child: Notice('Past tasks will show up here.'));
        }
        return _rows(done.length, key: 'history', (i) => _HistoryRow(done[i]));
    }
  }

  /// Switching tabs changes [key], which replays the staggered entrance.
  /// [ids] lets rows keep their state when one above them goes away, so the
  /// rest glide up instead of entering again.
  Widget _rows(
    int count,
    Widget Function(int) row, {
    required String key,
    List<String?>? ids,
  }) =>
      SliverList.builder(
        key: ValueKey(key),
        itemCount: count,
        findChildIndexCallback: ids == null
            ? null
            : (key) {
                final i = ids.indexOf((key as ValueKey<String?>).value);
                return i < 0 ? null : i;
              },
        itemBuilder: (_, i) => Entrance.item(i,
            key: ids == null ? null : ValueKey(ids[i]), child: row(i)),
      );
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

/// The rounded colour row shared by all three lists.
class _Pill extends StatelessWidget {
  const _Pill(
      {required this.color,
      required this.leading,
      required this.title,
      required this.detail,
      this.struck = false,
      this.trailing});

  final Color color;
  final Widget leading;
  final String title;
  final Widget detail;
  final bool struck;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
        constraints: const BoxConstraints(minHeight: 72),
        decoration: BoxDecoration(
            color: color, borderRadius: BorderRadius.circular(36)),
        child: Row(children: [
          leading,
          const SizedBox(width: 12),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: TextStyle(
                      fontSize: 16,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                      decoration: struck ? TextDecoration.lineThrough : null,
                      decorationThickness: 2)),
              const SizedBox(height: 2),
              DefaultTextStyle.merge(
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w500),
                  child: detail),
            ]),
          ),
          if (trailing != null) trailing! else const SizedBox(width: 8),
        ]),
      );
}

String hoursLabel(double h) =>
    '${h % 1 == 0 ? h.toInt() : h.toStringAsFixed(1)} hr';

String timeLeft(int dueAt, DateTime now) {
  final left = Duration(milliseconds: dueAt - now.millisecondsSinceEpoch);
  if (left.inMilliseconds <= 0) return 'Overdue';
  if (left.inMinutes < 1) return 'Less than a minute left';
  if (left.inHours < 1) return '${left.inMinutes} min left';
  if (left.inHours < 48) return '${left.inHours} hr left';
  return '${left.inDays} days left';
}

class TaskRow extends StatefulWidget {
  const TaskRow(
      {super.key,
      required this.task,
      required this.color,
      required this.onComplete});

  final TaskRecord task;
  final Color color;
  final Future<void> Function() onComplete;

  @override
  State<TaskRow> createState() => _TaskRowState();
}

class _TaskRowState extends State<TaskRow> with SingleTickerProviderStateMixin {
  late final _size = AnimationController(
      vsync: this, value: 1, duration: const Duration(milliseconds: 260));
  bool _done = false;

  @override
  void dispose() {
    _size.dispose();
    super.dispose();
  }

  Future<void> _complete() async {
    if (_done) return;
    final complete = widget.onComplete;
    HapticFeedback.mediumImpact();
    setState(() => _done = true);
    if (!reduceMotion(context)) {
      // Let the tick land, then fold the row away before saving: Firestore
      // drops it from the list the moment the write starts.
      await Future<void>.delayed(const Duration(milliseconds: 320));
      if (mounted) await _size.reverse().orCancel.catchError((_) {});
    }
    await complete();
    // Still here means the save failed, so bring the row back.
    if (mounted) {
      setState(() => _done = false);
      _size.forward();
    }
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final now = DateTime.now();
    final left = task.dueAt - now.millisecondsSinceEpoch;
    final urgent = left < (task.dueAt - task.createdAt) * 0.2;
    return SizeTransition(
      sizeFactor: CurvedAnimation(parent: _size, curve: Curves.easeInOutCubic),
      child: _Pill(
        color: widget.color,
        struck: _done,
        leading: Semantics(
          container: true,
          label: 'Complete ${task.taskName}',
          button: true,
          excludeSemantics: true,
          onTap: _complete,
          child: InkResponse(
            onTap: _complete,
            radius: 28,
            child: SizedBox.square(
              dimension: 48,
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _done ? Bloom.ink : Colors.white,
                    border: Border.all(color: Bloom.ink, width: 2),
                  ),
                  child: AnimatedScale(
                    scale: _done ? 1 : 0,
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutBack,
                    child: const Icon(Icons.check_rounded,
                        size: 22, color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
        ),
        title: task.taskName,
        detail: Row(children: [
          if (urgent) ...[
            const Icon(Icons.schedule_rounded, size: 16),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(timeLeft(task.dueAt, now),
                style: urgent
                    ? const TextStyle(fontWeight: FontWeight.w800)
                    : null),
          ),
        ]),
      ),
    );
  }
}

class _RecommendedRow extends StatefulWidget {
  const _RecommendedRow(
      {required this.item, required this.color, required this.onAdd});
  final Recommendation item;
  final Color color;
  final Future<void> Function() onAdd;

  @override
  State<_RecommendedRow> createState() => _RecommendedRowState();
}

class _RecommendedRowState extends State<_RecommendedRow> {
  bool _added = false;

  Future<void> _add() async {
    HapticFeedback.lightImpact();
    setState(() => _added = true);
    await widget.onAdd();
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (mounted) setState(() => _added = false);
  }

  @override
  Widget build(BuildContext context) => _Pill(
        color: widget.color,
        leading: const SizedBox(width: 4),
        title: widget.item.name,
        detail: Text(
            _added ? 'Added to your tasks' : hoursLabel(widget.item.hours)),
        trailing: IconButton(
          tooltip: 'Add ${widget.item.name}',
          onPressed: _added ? null : _add,
          style: IconButton.styleFrom(
              fixedSize: const Size(48, 48),
              backgroundColor: Colors.white,
              disabledBackgroundColor: Bloom.ink,
              foregroundColor: Bloom.ink,
              disabledForegroundColor: Colors.white),
          icon: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (child, a) =>
                ScaleTransition(scale: a, child: child),
            child: Icon(_added ? Icons.check_rounded : Icons.add_rounded,
                key: ValueKey(_added)),
          ),
        ),
      );
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow(this.task);
  final TaskRecord task;

  @override
  Widget build(BuildContext context) {
    final missed = task.status == TaskStatus.missed;
    final onTime = task.onTime ?? true;
    return _Pill(
      color: Bloom.mist,
      leading: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: missed
                ? Colors.white
                : onTime
                    ? Bloom.mint
                    : Bloom.butter),
        child: Icon(
            missed
                ? Icons.remove_rounded
                : onTime
                    ? Icons.check_rounded
                    : Icons.schedule_rounded,
            size: 22),
      ),
      title: task.taskName,
      detail: Text([
        missed
            ? 'Missed'
            : onTime
                ? 'On time'
                : 'Late',
        MaterialLocalizations.of(context).formatShortMonthDay(
            DateTime.fromMillisecondsSinceEpoch(
                task.completedAt ?? task.dueAt)),
      ].join(', ')),
    );
  }
}
