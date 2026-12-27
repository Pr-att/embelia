import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:embelia/features/tasks/add_task_sheet.dart';
import 'package:embelia/core/bloom.dart';

/// Hosts the three tabs. The bar stays put while the pages slide, and each
/// tab keeps its scroll position and state.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) => Scaffold(
        extendBody: true,
        body: shell,
        bottomNavigationBar: BloomNavBar(
          index: shell.currentIndex,
          onSelect: (i) =>
              shell.goBranch(i, initialLocation: i == shell.currentIndex),
          onAdd: () => showAddTaskSheet(context),
        ),
      );
}

/// Shows one tab at a time as a solid full page. Switching slides the old page
/// out and the new one in, towards the side its tab is on. Hidden tabs keep
/// their state but are offstage: not painted, tappable, focusable or ticking.
class TabPages extends StatefulWidget {
  const TabPages({super.key, required this.index, required this.children});
  final int index;
  final List<Widget> children;

  @override
  State<TabPages> createState() => _TabPagesState();
}

class _TabPagesState extends State<TabPages>
    with SingleTickerProviderStateMixin {
  late final _slide = AnimationController(
      vsync: this, value: 1, duration: const Duration(milliseconds: 340));
  late final _curve =
      CurvedAnimation(parent: _slide, curve: Curves.easeOutCubic);
  late int _from = widget.index;

  @override
  void didUpdateWidget(TabPages old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    _from = old.index;
    reduceMotion(context) ? _slide.value = 1 : _slide.forward(from: 0);
  }

  @override
  void dispose() {
    _curve.dispose();
    _slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _slide,
        builder: (_, __) {
          final side = widget.index > _from ? 1.0 : -1.0;
          return Stack(
            fit: StackFit.expand,
            children: [
              for (final (i, child) in widget.children.indexed)
                Offstage(
                  offstage:
                      i != widget.index && (i != _from || _slide.isCompleted),
                  child: FractionalTranslation(
                    translation: Offset(
                        i == widget.index
                            ? side * (1 - _curve.value)
                            : -side * _curve.value,
                        0),
                    child: IgnorePointer(
                      ignoring: i != widget.index,
                      child: ExcludeFocus(
                        excluding: i != widget.index,
                        child: TickerMode(
                          enabled: i == widget.index,
                          child: RepaintBoundary(
                            child:
                                ColoredBox(color: Colors.white, child: child),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      );
}

class BloomNavBar extends StatelessWidget {
  const BloomNavBar(
      {super.key,
      required this.index,
      required this.onSelect,
      required this.onAdd});

  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onAdd;

  static const _items = [
    ('Home', Icons.home_outlined, Icons.home_rounded),
    ('Chat', Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded),
    ('Help', Icons.help_outline_rounded, Icons.help_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final duration = reduceMotion(context)
        ? Duration.zero
        : const Duration(milliseconds: 260);
    // Content fades out behind the bar rather than showing beneath it.
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x00FFFFFF), Colors.white],
            stops: [0, 0.6]),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Align(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Material(
              color: Bloom.ink,
              shape: const StadiumBorder(),
              clipBehavior: Clip.antiAlias,
              child: SizedBox(
                height: 72,
                child: Row(children: [
                  const SizedBox(width: 10),
                  for (final (i, (label, icon, activeIcon)) in _items.indexed)
                    Expanded(
                      child: Semantics(
                        selected: i == index,
                        button: true,
                        child: InkWell(
                          customBorder: const StadiumBorder(),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            onSelect(i);
                          },
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              AnimatedScale(
                                scale: i == index ? 1.12 : 1,
                                duration: duration,
                                curve: Curves.easeOutBack,
                                child: Icon(i == index ? activeIcon : icon,
                                    size: 24,
                                    color: i == index
                                        ? Colors.white
                                        : const Color(0xFFC4CCE2)),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                label,
                                textScaler: MediaQuery.textScalerOf(context)
                                    .clamp(maxScaleFactor: 1.3),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: i == index
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: i == index
                                      ? Colors.white
                                      : const Color(0xFFC4CCE2),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  AnimatedSize(
                    duration: duration,
                    curve: Curves.easeOutCubic,
                    child: index == 0
                        ? Padding(
                            padding: const EdgeInsets.only(left: 4, right: 9),
                            child: PressScale(
                              child: IconButton(
                                tooltip: 'Add task',
                                onPressed: onAdd,
                                icon: const Icon(Icons.add_rounded, size: 28),
                                style: IconButton.styleFrom(
                                  fixedSize: const Size(54, 54),
                                  backgroundColor: Bloom.coral,
                                  foregroundColor: Bloom.ink,
                                ),
                              ),
                            ),
                          )
                        : const SizedBox(width: 10, height: 54),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
