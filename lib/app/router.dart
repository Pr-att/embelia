import 'package:embelia/features/user/user_cubit.dart';
import 'package:embelia/features/account/auth_service.dart';
import 'package:embelia/features/account/sign_in_screen.dart';
import 'package:embelia/features/assistant/chat_screen.dart';
import 'package:embelia/features/garden/garden_screen.dart';
import 'package:embelia/features/help/help_screen.dart';
import 'package:embelia/features/home/home_screen.dart';
import 'package:embelia/features/user/questionnaire_screen.dart';
import 'package:embelia/app/app_shell.dart';
import 'package:embelia/core/bloom.dart';
import 'package:embelia/core/logger.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

final GoRouter router = GoRouter(
  routes: <RouteBase>[
    GoRoute(
      name: Routes.signIn,
      path: Routes.signIn,
      pageBuilder: (_, state) => _fadePage(state, const SignInScreen()),
    ),
    GoRoute(
      name: Routes.questionnaire,
      path: Routes.questionnaire,
      pageBuilder: (_, state) => _fadePage(state, const QuestionnaireScreen()),
    ),
    StatefulShellRoute(
      pageBuilder: (_, state, shell) =>
          _fadePage(state, AppShell(shell: shell)),
      navigatorContainerBuilder: (_, shell, children) =>
          TabPages(index: shell.currentIndex, children: children),
      branches: [
        _tab(Routes.home, const HomeScreen()),
        _tab(Routes.garden, const GardenScreen()),
        _tab(Routes.chat, const ChatScreen()),
        // Preloaded so its questions are there when the page slides in.
        _tab(Routes.help, const HelpScreen(), preload: true),
      ],
    ),
  ],
);

/// Opens the first screen for a signed-in user. Await it while the current
/// screen is still up: deciding before navigating is what stops home from
/// flashing past on the way to the questionnaire.
Future<void> openApp(BuildContext context) async {
  final user = context.read<UserCubit>();
  final auth = context.read<AuthService>();
  router.goNamed(await firstScreen(
      profileReady: auth.profileReady, check: user.hasProfile));
}

/// Home when the health profile is finished, otherwise the questionnaire. If
/// [check] fails or hangs, home opens because it can show the error and retry.
Future<String> firstScreen(
    {required bool profileReady,
    required Future<bool> Function() check}) async {
  if (profileReady) return Routes.home;
  try {
    return await check().timeout(const Duration(seconds: 8))
        ? Routes.home
        : Routes.questionnaire;
  } catch (e) {
    logger.e('Could not check the health profile: $e');
    return Routes.home;
  }
}

StatefulShellBranch _tab(String route, Widget screen, {bool preload = false}) =>
    StatefulShellBranch(preload: preload, routes: [
      GoRoute(
        name: route,
        path: route,
        pageBuilder: (_, state) =>
            NoTransitionPage(key: state.pageKey, child: screen),
      ),
    ]);

/// Fades the new screen in while it settles from slightly enlarged.
CustomTransitionPage<void> _fadePage(GoRouterState state, Widget child) =>
    CustomTransitionPage(
      key: state.pageKey,
      transitionDuration: const Duration(milliseconds: 420),
      child: child,
      transitionsBuilder: (context, animation, _, child) {
        if (reduceMotion(context)) return child;
        final curved =
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
              scale: Tween(begin: 1.04, end: 1.0).animate(curved),
              child: child),
        );
      },
    );

// Route names double as paths.
class Routes {
  static const String signIn = '/';
  static const String home = '/homeScreen';
  static const String questionnaire = '/userHeathProfile';
  static const String garden = '/garden';
  static const String help = '/kFAQ';
  static const String chat = '/chatBotScreen';
}
