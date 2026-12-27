import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:embelia/core/bloom.dart';
import 'package:embelia/features/help/help_cubit.dart';

class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  final _query = TextEditingController();
  late final _common = context.read<HelpCubit>().common(12);

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _search() {
    final text = _query.text.trim();
    if (text.isEmpty) return;
    FocusScope.of(context).unfocus();
    context.read<HelpCubit>().ask(text);
  }

  @override
  Widget build(BuildContext context) {
    final side = gutter(context);
    return CustomScrollView(slivers: [
      SliverToBoxAdapter(
        child: BlockHeader(
          color: Bloom.butter,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Help', style: Bloom.title.copyWith(fontSize: 30)),
            const SizedBox(height: 4),
            const Text('Answers about mental health',
                style: TextStyle(fontSize: 16, fontStyle: FontStyle.italic)),
            const SizedBox(height: 18),
            TextField(
              controller: _query,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                hintText: 'What is anxiety?',
                fillColor: Colors.white,
                suffixIcon: Padding(
                  padding: const EdgeInsets.all(4),
                  child: IconButton(
                    tooltip: 'Search',
                    onPressed: _search,
                    icon: const Icon(Icons.search_rounded),
                    style: IconButton.styleFrom(
                        backgroundColor: Bloom.ink,
                        foregroundColor: Colors.white),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
          ]),
        ),
      ),
      SliverPadding(
        padding: EdgeInsets.fromLTRB(side, 20, side, 0),
        sliver: SliverToBoxAdapter(
          child: BlocBuilder<HelpCubit, HelpState>(
            builder: (_, state) => switch (state) {
              HelpLoading() => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: FlowerSpinner())),
              HelpLoaded(:final answer) => Entrance(
                  key: ValueKey(answer),
                  child: Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 24),
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                        color: Bloom.mint,
                        borderRadius: BorderRadius.circular(28)),
                    child: SelectableText(answer,
                        style: const TextStyle(fontSize: 16, height: 1.55)),
                  ),
                ),
              _ => const SizedBox.shrink(),
            },
          ),
        ),
      ),
      SliverPadding(
        padding: EdgeInsets.fromLTRB(
            side, 0, side, MediaQuery.paddingOf(context).bottom + 16),
        sliver: SliverToBoxAdapter(
          child: FutureBuilder(
            future: _common,
            builder: (_, snap) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(left: 6, bottom: 12),
                  child: Text('Common questions',
                      style:
                          TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                ),
                for (final item in snap.data ?? const [])
                  _Question(item.question, item.answer),
              ],
            ),
          ),
        ),
      ),
    ]);
  }
}

class _Question extends StatelessWidget {
  const _Question(this.question, this.answer);
  final String question;
  final String answer;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: Bloom.mist,
          borderRadius: BorderRadius.circular(28),
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            shape: const Border(),
            collapsedShape: const Border(),
            iconColor: Bloom.ink,
            collapsedIconColor: Bloom.muted,
            tilePadding:
                const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
            childrenPadding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
            expandedAlignment: Alignment.centerLeft,
            title: Text(question,
                style: const TextStyle(
                    fontSize: 16,
                    height: 1.35,
                    fontWeight: FontWeight.w700,
                    color: Bloom.ink)),
            children: [
              Text(answer, style: const TextStyle(fontSize: 15, height: 1.55))
            ],
          ),
        ),
      );
}
