import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:embelia/utils/health_score.dart';
import 'package:embelia/utils/heart_score.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../authentication/cubit/user_data_firebase_cubit.dart';
import '../geminiAI/open_ai.dart';
import '../authentication/user_auth.dart';
import '../routes/router.dart';
import '../ui/bloom.dart';
import '../utils/constants.dart';

/// Saves the finished questionnaire and its score, then opens home.
class UserHealthProfile extends StatelessWidget {
  const UserHealthProfile({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.read<UserDataFirebaseCubit>();
    // Opened from home to change answers, rather than on the way in.
    final updating = context.canPop();
    return HealthQuestionnaire(
      initial: user.answers,
      onClose: updating ? context.pop : null,
      onFinish: (answers) async {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(UserAuth().userEmail)
            .set({
          ...answers,
          // For older versions of the app. This one works it out from the
          // answers every time.
          'assessmentScore': HealthScore.from(answers)?.total ?? 0,
          'healthProfileCreated': true,
        }, SetOptions(merge: true));
        await UserAuth.setProfileReady(true);
        if (updating) await user.init();
        if (!context.mounted) return;
        updating
            ? context.pop()
            : context.goNamed(MyAppRouteConstants.homeScreen);
      },
    );
  }
}

/// One questionnaire page. [id] is the Firestore field and scoring key, and
/// [options] are scoring values, so neither can be reworded freely.
class Question {
  const Question.number(this.id, this.text, this.min, this.max, this.unit,
      {required this.start, this.step = 1, this.hint})
      : options = const [],
        many = false;
  const Question.choice(this.id, this.text, this.options,
      {this.many = false, this.hint})
      : min = 0,
        max = 0,
        start = 0,
        step = 1,
        unit = '';

  final String id;
  final String text;
  final List<String> options;

  /// Any number of [options] can be picked, including none.
  final bool many;
  final double min;
  final double max;

  /// Where the slider begins.
  final double start;
  final double step;
  final String unit;
  final String? hint;
}

final questions = [
  const Question.number('Age', 'How old are you?', 18, 80, 'years', start: 25),
  const Question.number('Height', 'How tall are you?', 140, 200, 'cm',
      start: 170),
  const Question.number('Weight', 'What do you weigh?', 40, 150, 'kg',
      start: 65),
  const Question.number('Avg. Hours of Sleep',
      'How long do you sleep each night?', 3, 12, 'hours',
      start: 7, step: 0.5),
  const Question.number('Weekly Activity Minutes',
      'How many minutes do you exercise in a week?', 0, 420, 'minutes a week',
      start: 60,
      step: 15,
      hint: 'Count anything that makes you breathe harder, like a brisk walk.'),
  const Question.number('Fruit and Vegetables',
      'How much fruit and veg do you eat each day?', 0, 10, 'portions a day',
      start: 2, hint: 'One portion is about a handful.'),
  Question.choice('Smoking Habits', 'Do you smoke or vape?',
      HealthScore.smoking.keys.toList()),
  const Question.choice('Gender', 'Select your gender', ['Male', 'Female']),
  const Question.choice(
      HeartScore.conditionsField,
      'Has a doctor told you that you have any of these?',
      HeartScore.conditions,
      many: true,
      hint: 'Pick all that apply.'),
  const Question.choice('Diet', 'What is your dietary preference?',
      ['Balanced', 'Vegetarian', 'Vegan', 'Non Vegetarian', 'Paleo', 'Keto']),
  const Question.choice('Alcohol Consumption', 'How much alcohol do you drink?',
      ['Low', 'Moderate', 'High', 'Non-Drinker']),
];

class HealthQuestionnaire extends StatefulWidget {
  const HealthQuestionnaire(
      {super.key,
      required this.onFinish,
      this.initial = const {},
      this.onClose});

  /// Earlier answers to start from.
  final Map<String, dynamic> initial;

  /// Leaves without saving. Null when the answers are needed to go on.
  final VoidCallback? onClose;
  final Future<void> Function(Map<String, dynamic> answers) onFinish;

  @override
  State<HealthQuestionnaire> createState() => _HealthQuestionnaireState();
}

class _HealthQuestionnaireState extends State<HealthQuestionnaire> {
  final _pages = PageController();
  late final _answers = <String, dynamic>{
    for (final q in questions)
      if (widget.initial[q.id] != null) q.id: widget.initial[q.id],
  };
  int _index = 0;
  bool _moving = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _go(int index) async {
    if (_moving) return;
    _moving = true;
    setState(() => _index = index);
    if (reduceMotion(context)) {
      _pages.jumpToPage(index);
    } else {
      await _pages.animateToPage(index,
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic);
    }
    _moving = false;
  }

  void _toggle(Question q, String option) {
    if (_moving || _saving) return;
    HapticFeedback.selectionClick();
    final picked = _picked(q);
    setState(() => _answers[q.id] = [
          for (final o in q.options)
            if (picked.contains(o) != (o == option)) o
        ]);
  }

  List<Object?> _picked(Question q) {
    final a = _answers[q.id];
    return a is List ? a : const [];
  }

  Future<void> _answer(Question q, Object value) async {
    if (_moving || _saving) return;
    HapticFeedback.selectionClick();
    setState(() {
      _answers[q.id] = value;
      _error = null;
    });
    if (_index < questions.length - 1) return _go(_index + 1);
    setState(() => _saving = true);
    try {
      await widget.onFinish(Map.of(_answers));
    } catch (e) {
      logger.e('Saving the health profile failed: $e');
      _error = "We couldn't save your answers. Please try again.";
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: _index == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && !_saving) _go(_index - 1);
        },
        child: Scaffold(
          body: Column(children: [
            BlockHeader(
              color: (_index ~/ 3).isEven ? Bloom.sky : Bloom.mint,
              child: SizedBox(
                height: 112,
                child: Row(children: [
                  AnimatedSize(
                    duration: reduceMotion(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    child: _index == 0 && widget.onClose == null
                        ? const SizedBox(height: 48)
                        : Padding(
                            padding: const EdgeInsets.only(right: 14),
                            child: IconButton(
                              tooltip:
                                  _index == 0 ? 'Close' : 'Previous question',
                              onPressed: _saving
                                  ? null
                                  : _index == 0
                                      ? widget.onClose
                                      : () => _go(_index - 1),
                              icon: Icon(_index == 0
                                  ? Icons.close_rounded
                                  : Icons.arrow_back_rounded),
                              style: IconButton.styleFrom(
                                  fixedSize: const Size(48, 48),
                                  backgroundColor: Colors.white,
                                  foregroundColor: Bloom.ink,
                                  disabledBackgroundColor: Colors.white),
                            ),
                          ),
                  ),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('About you', style: Bloom.title),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                              'Question ${_index + 1} of ${questions.length}',
                              style: const TextStyle(
                                  fontSize: 15, fontStyle: FontStyle.italic)),
                        ),
                      ],
                    ),
                  ),
                  // The daisy opens as the questionnaire fills in.
                  Flower(
                      size: 108,
                      petals: 10 * (_index + 1) / questions.length,
                      duration: const Duration(milliseconds: 600)),
                ]),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pages,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: questions.length,
                itemBuilder: (_, i) => _page(questions[i]),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                    gutter(context), 8, gutter(context), 16),
                child: _error != null
                    ? Text(_error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Bloom.error, fontWeight: FontWeight.w600))
                    : Text(
                        "${OpenAi.isOn ? 'OpenAI' : "Google's Gemini AI"} reads these answers to write your "
                        'tasks and chat replies.',
                        textAlign: TextAlign.center,
                        style:
                            const TextStyle(fontSize: 14, color: Bloom.muted)),
              ),
            ),
          ]),
        ),
      );

  Widget _page(Question q) => Center(
        child: SingleChildScrollView(
          padding:
              EdgeInsets.symmetric(horizontal: gutter(context), vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(q.text, textAlign: TextAlign.center, style: Bloom.title),
              if (q.hint != null) ...[
                const SizedBox(height: 8),
                Text(q.hint!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 16, color: Bloom.muted)),
              ],
              const SizedBox(height: 28),
              if (q.options.isEmpty)
                _NumberInput(
                  question: q,
                  initial: double.tryParse('${_answers[q.id]}'),
                  onNext: (v) => _answer(q, v),
                )
              else
                for (final o in q.options)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _option(q, o),
                  ),
              if (q.many) ...[
                const SizedBox(height: 14),
                PressScale(
                  child: FilledButton(
                    onPressed: () => _answer(q, _picked(q)),
                    child: Text(_picked(q).isEmpty ? 'None of these' : 'Next'),
                  ),
                ),
              ],
            ],
          ),
        ),
      );

  Widget _option(Question q, String option) {
    final selected =
        q.many ? _picked(q).contains(option) : _answers[q.id] == option;
    return Semantics(
      selected: selected,
      child: PressScale(
        child: FilledButton(
          onPressed: () => q.many ? _toggle(q, option) : _answer(q, option),
          style: FilledButton.styleFrom(
            backgroundColor: selected ? Bloom.ink : Bloom.mist,
            foregroundColor: selected ? Colors.white : Bloom.ink,
          ),
          child: selected && _saving
              ? const FlowerSpinner(size: 32)
              : Text(option, textAlign: TextAlign.center),
        ),
      ),
    );
  }
}

class _NumberInput extends StatefulWidget {
  const _NumberInput(
      {required this.question, required this.initial, required this.onNext});
  final Question question;
  final double? initial;
  final ValueChanged<String> onNext;

  @override
  State<_NumberInput> createState() => _NumberInputState();
}

class _NumberInputState extends State<_NumberInput> {
  late double _value = _snap(widget.initial ?? widget.question.start);

  double _snap(double v) {
    final q = widget.question;
    return ((v / q.step).round() * q.step).clamp(q.min, q.max).toDouble();
  }

  void _set(double v) {
    final next = _snap(v);
    if (next == _value) return;
    HapticFeedback.selectionClick();
    setState(() => _value = next);
  }

  String _format(double v) => v % 1 == 0 ? '${v.toInt()}' : '$v';

  @override
  Widget build(BuildContext context) {
    final q = widget.question;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        _step(Icons.remove_rounded, 'Less',
            _value > q.min ? () => _set(_value - q.step) : null),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(children: [
              Text(_format(_value),
                  style: const TextStyle(
                      fontSize: 72,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -2)),
              Text(q.unit,
                  style: const TextStyle(fontSize: 17, color: Bloom.muted)),
            ]),
          ),
        ),
        _step(Icons.add_rounded, 'More',
            _value < q.max ? () => _set(_value + q.step) : null),
      ]),
      const SizedBox(height: 20),
      Slider(
        value: _value,
        min: q.min,
        max: q.max,
        divisions: ((q.max - q.min) / q.step).round(),
        semanticFormatterCallback: (v) => '${_format(v)} ${q.unit}',
        onChanged: _set,
      ),
      const SizedBox(height: 24),
      PressScale(
        child: FilledButton(
            onPressed: () => widget.onNext(_format(_value)),
            child: const Text('Next')),
      ),
    ]);
  }

  Widget _step(IconData icon, String label, VoidCallback? onTap) => IconButton(
        tooltip: label,
        onPressed: onTap,
        icon: Icon(icon),
        style: IconButton.styleFrom(
            fixedSize: const Size(56, 56),
            backgroundColor: Bloom.mist,
            foregroundColor: Bloom.ink),
      );
}
