import 'package:flutter/material.dart';

import 'package:embelia/core/bloom.dart';
import 'package:embelia/features/garden/garden.dart';

Future<void> showGuestBook(BuildContext context, Set<Guest> met) =>
    showBloomSheet(context, (_) => GuestBook(met: met));

/// A guest, or only its outline while it hasn't come yet.
class GuestPicture extends StatelessWidget {
  const GuestPicture(this.guest,
      {super.key, required this.met, required this.size});
  final Guest guest;
  final bool met;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(guest.picture,
      width: size,
      height: size,
      color: met ? null : const Color(0xFFC4CCE2),
      excludeFromSemantics: true);
}

class GuestBook extends StatefulWidget {
  const GuestBook({super.key, required this.met});
  final Set<Guest> met;

  @override
  State<GuestBook> createState() => _GuestBookState();
}

class _GuestBookState extends State<GuestBook> {
  late Guest _shown =
      Guest.values.firstWhere(widget.met.contains, orElse: () => Guest.bee);

  @override
  Widget build(BuildContext context) {
    final met = widget.met.contains(_shown);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Guest book', style: Bloom.title),
            const SizedBox(height: 2),
            Text('${widget.met.length} of ${Guest.values.length} met',
                style: const TextStyle(fontSize: 15, color: Bloom.muted)),
            const SizedBox(height: 14),
            Semantics(
              liveRegion: true,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                decoration: BoxDecoration(
                    color: Bloom.butter,
                    borderRadius: BorderRadius.circular(28)),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(met ? _shown.label : _shown.hint,
                          style: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(
                          met
                              ? _shown.fact
                              : 'Check in, then look in your garden.',
                          style: const TextStyle(fontSize: 15, height: 1.4)),
                    ]),
              ),
            ),
            const SizedBox(height: 14),
            GridView.extent(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              maxCrossAxisExtent: 84,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              children: [
                for (final g in Guest.values)
                  Semantics(
                    button: true,
                    selected: g == _shown,
                    label: widget.met.contains(g) ? g.label : g.hint,
                    child: Material(
                      color: g == _shown ? Bloom.butter : Bloom.mist,
                      borderRadius: BorderRadius.circular(22),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => setState(() => _shown = g),
                        child: Center(
                            child: GuestPicture(g,
                                met: widget.met.contains(g), size: 56)),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
