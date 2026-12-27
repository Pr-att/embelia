import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../authentication/cubit/user_data_firebase_cubit.dart';
import '../authentication/user_auth.dart';
import '../server/user_task_model.dart';
import 'bloom.dart';

/// Saves a task for the signed-in user. [dueAt] defaults to [hours] from now.
Future<void> addTask(UserDataFirebaseCubit cubit, String name, double hours,
    {int? dueAt}) {
  // addUserTaskData reads the name from the cubit, so set it first.
  cubit.taskName = name;
  return cubit.addUserTaskData(
    DataSchema(
      name: UserAuth().userName.toString(),
      email: UserAuth().userEmail,
      taskName: name,
      taskStartTime: DateTime.now().millisecondsSinceEpoch,
      taskTotalTime: hours,
    ).toMap(),
    dueAt: dueAt,
  );
}

Future<void> showAddTaskSheet(BuildContext context) {
  final cubit = context.read<UserDataFirebaseCubit>();
  return showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 600),
    builder: (_) => AddTaskForm(
      onAdd: (name, hours, dueAt) => addTask(cubit, name, hours, dueAt: dueAt),
    ),
  );
}

class AddTaskForm extends StatefulWidget {
  const AddTaskForm({super.key, required this.onAdd});
  final void Function(String name, double hours, int? dueAt) onAdd;

  @override
  State<AddTaskForm> createState() => _AddTaskFormState();
}

class _AddTaskFormState extends State<AddTaskForm> {
  final _name = TextEditingController();
  double _hours = 1;
  int _due = 0; // 0 = after the hours above, 1 = end of day
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Give your task a name');
      return;
    }
    final now = DateTime.now();
    widget.onAdd(
      name,
      _hours,
      _due == 1
          ? DateTime(now.year, now.month, now.day, 23, 59, 59)
              .millisecondsSinceEpoch
          : null,
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final hours = _hours % 1 == 0 ? _hours.toInt().toString() : '$_hours';
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          24, 0, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('New task', style: Bloom.title),
            const SizedBox(height: 20),
            TextField(
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              decoration: InputDecoration(
                  hintText: 'Walk for 20 minutes', errorText: _error),
            ),
            const SizedBox(height: 20),
            Row(children: [
              const Expanded(
                child: Text('Time needed',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              _step(Icons.remove_rounded, 'Less time',
                  _hours > 0.5 ? () => setState(() => _hours -= 0.5) : null),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 76),
                child: Text('$hours hr',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              _step(Icons.add_rounded, 'More time',
                  _hours < 24 ? () => setState(() => _hours += 0.5) : null),
            ]),
            const SizedBox(height: 20),
            BloomTabs(
              labels: ['Due in $hours hr', 'End of day'],
              index: _due,
              onChanged: (i) => setState(() => _due = i),
              track: Bloom.mist,
            ),
            const SizedBox(height: 24),
            PressScale(
              child: FilledButton(
                  onPressed: _submit, child: const Text('Add task')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _step(IconData icon, String label, VoidCallback? onTap) => IconButton(
        tooltip: label,
        onPressed: onTap,
        icon: Icon(icon),
        style: IconButton.styleFrom(
            fixedSize: const Size(48, 48),
            backgroundColor: Bloom.mist,
            foregroundColor: Bloom.ink),
      );
}
