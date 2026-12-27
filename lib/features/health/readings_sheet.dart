import 'package:embelia/core/format.dart';
import 'package:flutter/material.dart';

import 'package:embelia/core/bloom.dart';
import 'package:embelia/core/logger.dart';

/// Takes the user's own test results. Every test is optional.
class ReadingsForm extends StatefulWidget {
  const ReadingsForm({super.key, required this.initial, required this.onSave});
  final Map<String, dynamic> initial;
  final Future<void> Function(Map<String, dynamic> readings) onSave;

  @override
  State<ReadingsForm> createState() => _ReadingsFormState();
}

class _ReadingsFormState extends State<ReadingsForm> {
  final _form = GlobalKey<FormState>();
  late final _text = {
    for (final id in ['systolic', 'diastolic', 'cholesterol', 'hdl', 'hba1c'])
      id: TextEditingController(text: _show(widget.initial[id])),
  };
  late final _on = {
    for (final id in ['pressureMedicine', 'cholesterolMedicine'])
      id: widget.initial[id] == true,
  };
  bool _saving = false;
  String? _error;

  static String _show(Object? v) => v is num ? trimNumber(v) : '';

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _raw(String id) => _text[id]!.text.trim().replaceAll(',', '.');

  /// A wrong unit or a slipped decimal point lands outside [min]–[max].
  /// [pair] is the other half of a two-number test, [below] a larger one.
  String? _check(String id, double min, double max,
      {String? pair, String? below}) {
    if (_raw(id).isEmpty) {
      return pair != null && _raw(pair).isNotEmpty ? 'Add both numbers' : null;
    }
    final v = double.tryParse(_raw(id));
    if (v == null || !(v >= min && v <= max)) {
      return 'Use ${_show(min)} to ${_show(max)}';
    }
    final limit = below == null ? null : double.tryParse(_raw(below));
    return limit != null && v >= limit ? 'Too high' : null;
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave({
        for (final id in _text.keys)
          if (_raw(id).isNotEmpty) id: double.parse(_raw(id)),
        ..._on,
      });
    } catch (e) {
      logger.e('Saving test results failed: $e');
      _error = "We couldn't save your results. Please try again.";
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
            24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
          top: false,
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('My test results', style: Bloom.title),
                const SizedBox(height: 4),
                const Text(
                    'Add the ones you have. Leave the rest empty. The AI '
                    'assistant reads them to answer you.',
                    style: TextStyle(
                        fontSize: 15,
                        fontStyle: FontStyle.italic,
                        color: Bloom.muted)),
                _heading('Blood pressure (mmHg)'),
                _pair(
                  _field('systolic', 'Upper',
                      () => _check('systolic', 70, 260, pair: 'diastolic')),
                  _field(
                      'diastolic',
                      'Lower',
                      () => _check('diastolic', 30, 160,
                          pair: 'systolic', below: 'systolic')),
                ),
                _toggle('pressureMedicine', 'I take blood pressure medicine'),
                _heading('Cholesterol (mg/dL)'),
                _pair(
                  _field('cholesterol', 'Total',
                      () => _check('cholesterol', 70, 500, pair: 'hdl')),
                  _field(
                      'hdl',
                      'HDL',
                      () => _check('hdl', 10, 150,
                          pair: 'cholesterol', below: 'cholesterol')),
                ),
                _toggle('cholesterolMedicine', 'I take cholesterol medicine'),
                _heading('Blood sugar (HbA1c, %)'),
                _field('hba1c', 'HbA1c', () => _check('hba1c', 3, 20)),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(_error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Bloom.error, fontWeight: FontWeight.w600)),
                  ),
                const SizedBox(height: 20),
                PressScale(
                  child: FilledButton(
                    onPressed: _save,
                    child: _saving
                        ? const FlowerSpinner(size: 32)
                        : const Text('Save'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 10),
        child: Text(text,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      );

  Widget _pair(Widget a, Widget b) =>
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: a),
        const SizedBox(width: 12),
        Expanded(child: b),
      ]);

  Widget _field(String id, String label, String? Function() check) =>
      TextFormField(
        controller: _text[id],
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.next,
        validator: (_) => check(),
        decoration: InputDecoration(labelText: label, errorMaxLines: 2),
      );

  Widget _toggle(String id, String label) => SwitchListTile.adaptive(
        contentPadding: const EdgeInsets.only(left: 4),
        activeTrackColor: Bloom.blue,
        title: Text(label, style: const TextStyle(fontSize: 15)),
        value: _on[id]!,
        onChanged: (v) => setState(() => _on[id] = v),
      );
}
