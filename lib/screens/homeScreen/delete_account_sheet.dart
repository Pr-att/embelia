import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../authentication/user_auth.dart';
import '../../ui/bloom.dart';
import 'auth_cubit.dart';
import 'settings_sheet.dart';

/// Works through [home], which stays put if the sheet is swiped away while the
/// account is being deleted.
Future<void> showDeleteAccountSheet(BuildContext home) => showBloomSheet(
      home,
      (_) => DeleteAccountForm(
        needsPassword: UserAuth.hasPassword,
        provider: UserAuth.hasApple ? 'Apple' : 'Google',
        onDelete: (password) => home.read<AuthCubit>().deleteAccount(home,
            password: password, beforeLeaving: () => forgetUser(home)),
      ),
    );

/// Makes sure it is really the user, and that they mean it.
class DeleteAccountForm extends StatefulWidget {
  const DeleteAccountForm(
      {super.key,
      required this.needsPassword,
      required this.provider,
      required this.onDelete});

  /// False for accounts that sign in with Google or Apple.
  final bool needsPassword;

  /// Who confirms it when there is no password.
  final String provider;

  /// Returns what went wrong, or null.
  final Future<String?> Function(String? password) onDelete;

  @override
  State<DeleteAccountForm> createState() => _DeleteAccountFormState();
}

class _DeleteAccountFormState extends State<DeleteAccountForm> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_busy) return;
    if (widget.needsPassword && _password.text.isEmpty) {
      setState(() => _error = 'Enter your password');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final error =
        await widget.onDelete(widget.needsPassword ? _password.text : null);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_busy,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
              24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
          child: SafeArea(
            top: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Delete your account?', style: Bloom.title),
                const SizedBox(height: 10),
                Text(
                  'This permanently deletes your profile, scores, check-ins, '
                  "test results and tasks. We can't get them back. "
                  '${widget.needsPassword ? 'Enter your password to confirm.' : 'You will confirm with ${widget.provider} first.'}',
                  style: const TextStyle(fontSize: 16, height: 1.5),
                ),
                if (widget.needsPassword) ...[
                  const SizedBox(height: 18),
                  TextField(
                    controller: _password,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    autofillHints: const [AutofillHints.password],
                    decoration: const InputDecoration(labelText: 'Password'),
                    onSubmitted: (_) => _delete(),
                  ),
                ],
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(_error!,
                        style: const TextStyle(
                            color: Bloom.error, fontWeight: FontWeight.w600)),
                  ),
                const SizedBox(height: 20),
                PressScale(
                  child: FilledButton(
                    onPressed: _delete,
                    style: FilledButton.styleFrom(backgroundColor: Bloom.error),
                    child: _busy
                        ? const FlowerSpinner(size: 32)
                        : const Text('Delete my account'),
                  ),
                ),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: _busy ? null : () => Navigator.pop(context),
                  child: const Text('Keep my account'),
                ),
              ],
            ),
          ),
        ),
      );
}
