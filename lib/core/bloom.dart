import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Embelia's look: colours, theme and the few animated pieces every screen
/// shares. One font family throughout; weight and italics do the rest.
abstract final class Bloom {
  static const ink = Color(0xFF16203B);
  static const muted = Color(0xFF515B75);
  static const blue = Color(0xFF2F4DE0);
  static const coral = Color(0xFFFF8A66);
  static const sky = Color(0xFFCFE2FF);
  static const butter = Color(0xFFFFDF80);
  static const mint = Color(0xFFBFEBD0);
  static const mist = Color(0xFFEEF3FC);
  static const error = Color(0xFFB3261E);

  /// Backgrounds that rotate through task rows.
  static const blocks = [butter, sky, mint];

  static const font = 'Plus Jakarta Sans';

  static const title = TextStyle(
      fontSize: 28,
      height: 1.15,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.5);

  static final ThemeData theme = _theme();

  static ThemeData _theme() {
    const scheme = ColorScheme.light(
      primary: blue,
      onPrimary: Colors.white,
      secondary: coral,
      onSecondary: ink,
      surface: Colors.white,
      onSurface: ink,
      onSurfaceVariant: muted,
      error: error,
    );
    OutlineInputBorder border([BorderSide side = BorderSide.none]) =>
        OutlineInputBorder(
            borderRadius: BorderRadius.circular(28), borderSide: side);
    const label =
        TextStyle(fontFamily: font, fontSize: 16, fontWeight: FontWeight.w700);

    final text = ThemeData(
      fontFamily: font,
    ).textTheme.apply(bodyColor: ink, displayColor: ink);

    return ThemeData(
      colorScheme: scheme,
      fontFamily: font,
      scaffoldBackgroundColor: Colors.white,
      splashFactory: InkSparkle.splashFactory,
      // Plus Jakarta Sans runs light, so plain text starts at medium.
      textTheme: text.copyWith(
        bodyMedium: text.bodyMedium!.copyWith(fontWeight: FontWeight.w500),
        bodyLarge: text.bodyLarge!.copyWith(fontWeight: FontWeight.w500),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: mist,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
        hintStyle: const TextStyle(color: muted, fontWeight: FontWeight.w400),
        border: border(),
        enabledBorder: border(),
        focusedBorder: border(const BorderSide(color: blue, width: 2)),
        errorBorder: border(const BorderSide(color: error, width: 1.5)),
        focusedErrorBorder: border(const BorderSide(color: error, width: 2)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 56),
          shape: const StadiumBorder(),
          textStyle: label,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: ink,
          shape: const StadiumBorder(),
          textStyle: label,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(36))),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ink,
        actionTextColor: butter,
        contentTextStyle: label.copyWith(fontSize: 15, color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      sliderTheme: const SliderThemeData(
        trackHeight: 12,
        activeTrackColor: coral,
        inactiveTrackColor: mist,
        thumbColor: ink,
        activeTickMarkColor: Colors.transparent,
        inactiveTickMarkColor: Colors.transparent,
      ),
    );
  }
}

bool reduceMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context);

/// Opens a bottom sheet above the tab bar. However tall it gets, it stops below
/// the status bar and camera cutout.
Future<void> showBloomSheet(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 600),
      builder: builder,
    );

/// Side padding that also keeps content readable on tablets and desktop.
double gutter(BuildContext context) =>
    math.max(20, (MediaQuery.sizeOf(context).width - 600) / 2);

/// Fades and lifts [child] into place once, [delay] ms after it first builds.
class Entrance extends StatelessWidget {
  const Entrance({super.key, this.delay = 0, required this.child});

  /// Stagger for item [index] of a list. Later items don't wait, so rows
  /// reached by scrolling never appear late.
  const Entrance.item(int index, {super.key, required this.child})
      : delay = index < 6 ? index * 60 : 0;

  final int delay;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return child;
    final total = 460 + delay;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(delay / total, 1, curve: Curves.easeOutCubic),
      builder: (_, t, child) => Opacity(
        opacity: t,
        child:
            Transform.translate(offset: Offset(0, (1 - t) * 18), child: child),
      ),
      child: child,
    );
  }
}

/// Shrinks its child slightly while pressed. Purely visual: the child keeps its
/// own tap handling and semantics.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child});
  final Widget child;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;
  void _set(bool v) => setState(() => _down = v);

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: AnimatedScale(
          scale: _down && !reduceMotion(context) ? 0.96 : 1,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          child: widget.child,
        ),
      );
}

/// The daisy. [petals] (0–10) says how many petals are in colour; a fraction
/// tints the next petal part of the way.
class FlowerPainter extends CustomPainter {
  const FlowerPainter(this.petals, {this.empty = Colors.white});
  final double petals;
  final Color empty;

  static const _petal = Rect.fromLTRB(-27, -142, 27, -34);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..scale(size.shortestSide / 300);
    for (var i = 0; i < 10; i++) {
      final color = Color.lerp(empty, Bloom.coral, (petals - i).clamp(0, 1))!;
      canvas
        ..drawOval(_petal, Paint()..color = color)
        ..rotate(math.pi / 5);
    }
    canvas.drawCircle(Offset.zero, 48, Paint()..color = Bloom.butter);
  }

  @override
  bool shouldRepaint(FlowerPainter old) =>
      old.petals != petals || old.empty != empty;
}

/// A daisy that opens to [petals], animating from wherever it was before.
class Flower extends StatelessWidget {
  const Flower(
      {super.key,
      required this.size,
      this.petals = 10,
      this.empty = Colors.white,
      this.duration = const Duration(milliseconds: 1300),
      this.centre});

  final double size;
  final double petals;
  final Color empty;
  final Duration duration;

  /// Builds the content of the yellow centre from the animated petal count.
  final Widget Function(double petals)? centre;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: petals),
          duration: reduceMotion(context) ? Duration.zero : duration,
          curve: Curves.easeOutCubic,
          builder: (_, v, __) => CustomPaint(
            painter: FlowerPainter(v, empty: empty),
            child: SizedBox.square(
                dimension: size, child: Center(child: centre?.call(v))),
          ),
        ),
      );
}

/// Loading indicator: a small daisy, turning.
class FlowerSpinner extends StatefulWidget {
  const FlowerSpinner({super.key, this.size = 48});
  final double size;

  @override
  State<FlowerSpinner> createState() => _FlowerSpinnerState();
}

class _FlowerSpinnerState extends State<FlowerSpinner>
    with SingleTickerProviderStateMixin {
  late final _turn =
      AnimationController(vsync: this, duration: const Duration(seconds: 3));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduceMotion(context) ? _turn.stop() : _turn.repeat();
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Loading',
        child: RotationTransition(
          turns: _turn,
          child: CustomPaint(
              size: Size.square(widget.size), painter: const FlowerPainter(10)),
        ),
      );
}

/// Pill tabs with a dark highlight that slides between options.
class BloomTabs extends StatelessWidget {
  const BloomTabs(
      {super.key,
      required this.labels,
      required this.index,
      required this.onChanged,
      this.track = Colors.transparent});

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final Color track;

  @override
  Widget build(BuildContext context) {
    // Longer labels get more room; +5 stands in for the side padding.
    final weights = [for (final l in labels) l.length + 5];
    final total = weights.reduce((a, b) => a + b);
    return Container(
      height: 54,
      padding: const EdgeInsets.all(4),
      decoration: ShapeDecoration(color: track, shape: const StadiumBorder()),
      child: LayoutBuilder(builder: (context, box) {
        final unit = box.maxWidth / total;
        final before = weights.take(index).fold(0, (a, b) => a + b);
        return Stack(children: [
          AnimatedPositioned(
            duration: reduceMotion(context)
                ? Duration.zero
                : const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            left: before * unit,
            width: weights[index] * unit,
            top: 0,
            bottom: 0,
            child: const DecoratedBox(
                decoration:
                    ShapeDecoration(color: Bloom.ink, shape: StadiumBorder())),
          ),
          Row(children: [
            for (final (i, label) in labels.indexed)
              Expanded(
                flex: weights[i],
                child: Semantics(
                  selected: i == index,
                  inMutuallyExclusiveGroup: true,
                  button: true,
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: () {
                      if (i == index) return;
                      HapticFeedback.selectionClick();
                      onChanged(i);
                    },
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 200),
                          style: TextStyle(
                            fontFamily: Bloom.font,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: i == index ? Colors.white : Bloom.muted,
                          ),
                          child: Text(label, maxLines: 1),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ]);
      }),
    );
  }
}

/// Full-width colour block with a rounded foot, used at the top of each tab.
class BlockHeader extends StatelessWidget {
  const BlockHeader({super.key, required this.color, required this.child});
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        padding: EdgeInsets.fromLTRB(gutter(context),
            MediaQuery.paddingOf(context).top + 14, gutter(context), 0),
        decoration: BoxDecoration(
          color: color,
          borderRadius:
              const BorderRadius.vertical(bottom: Radius.circular(40)),
        ),
        child: child,
      );
}

/// Centred message for empty, error and loading areas.
class Notice extends StatelessWidget {
  const Notice(this.message, {super.key, this.action, this.onAction});
  final String message;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Flower(size: 72, petals: 0, empty: Bloom.sky),
          const SizedBox(height: 16),
          Text(message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, color: Bloom.muted)),
          if (action != null) ...[
            const SizedBox(height: 8),
            TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(foregroundColor: Bloom.blue),
                child: Text(action!)),
          ],
        ]),
      );
}
