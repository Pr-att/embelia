import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../authentication/user_auth.dart';
import '../../localStorage/local_storage.dart';
import '../../routes/router.dart';
import '../../ui/bloom.dart';
import '../../utils/constants.dart';
import 'auth_init_cubit.dart';

class InitialScreen extends StatefulWidget {
  const InitialScreen({super.key});

  @override
  State<InitialScreen> createState() => _InitialScreenState();
}

class _InitialScreenState extends State<InitialScreen> {
  /// The form stays hidden until we know there is no session to restore, so
  /// returning users go from the flower straight into the app.
  bool _ready = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Only jump to home when there is a real Firebase session — that's what the
    // Firestore rules require. A persisted Google sign-in or a stored email
    // does NOT imply the user is authenticated with Firebase.
    UserAuth.isSignedIn().then((signedIn) {
      if (!mounted) return;
      if (signedIn) {
        openApp(context);
      } else {
        setState(() => _ready = true);
      }
    });
  }

  /// Signs in with [provider]. [signIn] says false if the user cancelled.
  Future<void> _with(String provider, Future<bool> Function() signIn) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (await signIn()) {
        await LocalStorage.setString('email', UserAuth().userEmail);
        await LocalStorage.setString('name', UserAuth().userName);
        if (mounted) await openApp(context);
      }
    } catch (e) {
      logger.e('$provider sign-in failed: $e');
      _error = e is FirebaseAuthException &&
              e.code == 'account-exists-with-different-credential'
          ? 'That email already has an account. Sign in the way you did before.'
          : "$provider sign-in didn't work. Please try again.";
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<AuthInitCubit, AuthInitState>(
        builder: (context, state) => SignInView(
          ready: _ready,
          busy: _busy ||
              state is AuthInitSignInLoading ||
              state is AuthInitSignUpLoading,
          error: switch (state) {
            AuthInitSignedInError(:final error) => error,
            AuthInitSignedUpError(:final error) => error,
            _ => _error,
          },
          onSignIn: (email, password) => context
              .read<AuthInitCubit>()
              .signInUsingEmailPassword(
                  email: email, password: password, context: context),
          onSignUp: (name, email, password) => context
              .read<AuthInitCubit>()
              .signUpUsingEmailPassword(
                  email: email,
                  password: password,
                  context: context,
                  name: name),
          onGoogle: () => _with(
              'Google', () async => await UserAuth.signInWithGoogle() != null),
          onApple: UserAuth.appleSupported
              ? () => _with('Apple', UserAuth.signInWithApple)
              : null,
        ),
      );
}

class SignInView extends StatefulWidget {
  const SignInView(
      {super.key,
      required this.ready,
      required this.busy,
      required this.error,
      required this.onSignIn,
      required this.onSignUp,
      required this.onGoogle,
      this.onApple});

  final bool ready;
  final bool busy;
  final String? error;
  final void Function(String email, String password) onSignIn;
  final void Function(String name, String email, String password) onSignUp;
  final VoidCallback onGoogle;

  /// Null where Apple sign-in isn't available.
  final VoidCallback? onApple;

  @override
  State<SignInView> createState() => _SignInViewState();
}

class _SignInViewState extends State<SignInView> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _signUp = false;
  bool _hidden = true;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    if (widget.busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final email = _email.text.trim();
    _signUp
        ? widget.onSignUp(_name.text.trim(), email, _password.text)
        : widget.onSignIn(email, _password.text);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final top = MediaQuery.paddingOf(context).top;
    final still = reduceMotion(context);
    return Scaffold(
      backgroundColor: Bloom.sky,
      body: Stack(children: [
        Positioned(
          left: size.width / 2 - 135,
          top: top + 26,
          child: const Flower(size: 460),
        ),
        Positioned(
          left: gutter(context) + 8,
          top: top + 20,
          child: const Text('Embelia',
              style: TextStyle(
                  fontSize: 44,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.3)),
        ),
        if (!widget.ready)
          Positioned(
            left: 0,
            right: 0,
            bottom: MediaQuery.paddingOf(context).bottom + 48,
            // Only a slow start stays here long enough to see this.
            child: const Center(
                child: Entrance(delay: 1200, child: FlowerSpinner(size: 44))),
          ),
        // The sheet scrolls over the flower, which also makes room for the
        // keyboard on small phones.
        AnimatedSlide(
          offset: Offset(0, widget.ready ? 0 : 1),
          duration: still ? Duration.zero : const Duration(milliseconds: 620),
          curve: Curves.easeOutCubic,
          child: CustomScrollView(
            physics: const ClampingScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                  child: SizedBox(height: top + size.height * 0.27)),
              SliverFillRemaining(
                hasScrollBody: false,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(36)),
                  ),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                        gutter(context),
                        28,
                        gutter(context),
                        24 + MediaQuery.paddingOf(context).bottom),
                    child: _formBody(still),
                  ),
                ),
              ),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _formBody(bool still) => Form(
        key: _form,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: _signUp ? 'Start ' : 'Good to see you '),
                  TextSpan(
                      text: _signUp ? 'blooming' : 'again',
                      style: const TextStyle(
                          fontStyle: FontStyle.italic,
                          fontWeight: FontWeight.w500)),
                ]),
                style: const TextStyle(
                    fontSize: 24, height: 1.25, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 18),
              BloomTabs(
                labels: const ['Sign in', 'Sign up'],
                index: _signUp ? 1 : 0,
                onChanged: (i) => setState(() => _signUp = i == 1),
                track: Bloom.mist,
              ),
              AnimatedSize(
                duration:
                    still ? Duration.zero : const Duration(milliseconds: 300),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: _signUp
                    ? _field('Name', _name,
                        hint: 'What should we call you?',
                        autofill: AutofillHints.name,
                        type: TextInputType.name,
                        validate: (v) =>
                            v.trim().isEmpty ? 'Enter your name' : null)
                    : const SizedBox(width: double.infinity),
              ),
              _field('Email', _email,
                  hint: 'you@example.com',
                  autofill: AutofillHints.email,
                  type: TextInputType.emailAddress,
                  validate: (v) => RegExp(r'^\S+@\S+\.\S+$').hasMatch(v.trim())
                      ? null
                      : 'Enter a valid email'),
              _field('Password', _password,
                  hint: 'At least 8 characters',
                  autofill: _signUp
                      ? AutofillHints.newPassword
                      : AutofillHints.password,
                  obscure: _hidden,
                  last: true,
                  suffix: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: IconButton(
                      tooltip: _hidden ? 'Show password' : 'Hide password',
                      onPressed: () => setState(() => _hidden = !_hidden),
                      icon: Icon(
                          _hidden
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          color: Bloom.muted),
                    ),
                  ),
                  validate: (v) =>
                      v.length < 8 ? 'Use at least 8 characters' : null),
              if (widget.error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 14, left: 6),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(widget.error!,
                        style: const TextStyle(
                            color: Bloom.error, fontWeight: FontWeight.w600)),
                  ),
                ),
              const SizedBox(height: 22),
              PressScale(
                child: FilledButton(
                  onPressed: widget.busy ? null : _submit,
                  style: FilledButton.styleFrom(
                      disabledBackgroundColor: Bloom.mist),
                  child: widget.busy
                      ? const FlowerSpinner(size: 34)
                      : Text(_signUp ? 'Create account' : 'Sign in'),
                ),
              ),
              const SizedBox(height: 6),
              TextButton.icon(
                onPressed: widget.busy ? null : widget.onGoogle,
                icon: Image.asset('assets/images/google_icon.png', height: 22),
                label: const Text('Continue with Google'),
              ),
              if (widget.onApple != null)
                TextButton.icon(
                  onPressed: widget.busy ? null : widget.onApple,
                  icon: const Icon(Icons.apple, size: 26),
                  label: const Text('Continue with Apple'),
                ),
            ],
          ),
        ),
      );

  Widget _field(String label, TextEditingController controller,
          {required String hint,
          required String autofill,
          required String? Function(String) validate,
          TextInputType? type,
          bool obscure = false,
          bool last = false,
          Widget? suffix}) =>
      Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(left: 6, bottom: 6),
            child: ExcludeSemantics(
              child: Text(label,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700)),
            ),
          ),
          Semantics(
            label: label,
            child: TextFormField(
              controller: controller,
              obscureText: obscure,
              autocorrect: false,
              keyboardType: type,
              autofillHints: [autofill],
              textInputAction:
                  last ? TextInputAction.done : TextInputAction.next,
              onFieldSubmitted: last ? (_) => _submit() : null,
              validator: (v) => validate(v ?? ''),
              decoration: InputDecoration(hintText: hint, suffixIcon: suffix),
            ),
          ),
        ]),
      );
}
