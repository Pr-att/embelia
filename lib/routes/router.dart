import 'package:embelia/authentication/cubit/user_data_firebase_cubit.dart';
import 'package:embelia/authentication/user_auth.dart';
import 'package:embelia/screens/InitialScreen/initial_screen.dart';
import 'package:embelia/screens/chat_bot.dart';
import 'package:embelia/screens/faq/faq.dart';
import 'package:embelia/screens/homeScreen/home_screen.dart';
import 'package:embelia/screens/user_health_profile.dart';
import 'package:embelia/ui/app_shell.dart';
import 'package:embelia/ui/bloom.dart';
import 'package:embelia/utils/constants.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

final GoRouter router = GoRouter(
  routes: <RouteBase>[
    GoRoute(
      name: MyAppRouteConstants.initialScreen,
      path: MyAppRouteConstants.initialScreen,
      pageBuilder: (_, state) => _fadePage(state, const InitialScreen()),
    ),
    GoRoute(
      name: MyAppRouteConstants.userHeathProfile,
      path: MyAppRouteConstants.userHeathProfile,
      pageBuilder: (_, state) => _fadePage(state, const UserHealthProfile()),
    ),
    StatefulShellRoute(
      pageBuilder: (_, state, shell) =>
          _fadePage(state, AppShell(shell: shell)),
      navigatorContainerBuilder: (_, shell, children) =>
          TabPages(index: shell.currentIndex, children: children),
      branches: [
        _tab(MyAppRouteConstants.homeScreen, const HomeScreen()),
        _tab(MyAppRouteConstants.chatBotScreen, const ChatBot()),
        // Preloaded so its questions are there when the page slides in.
        _tab(MyAppRouteConstants.kFAQ, const FAQ(), preload: true),
      ],
    ),
  ],
);

/// Opens the first screen for a signed-in user. Await it while the current
/// screen is still up: deciding before navigating is what stops home from
/// flashing past on the way to the questionnaire.
Future<void> openApp(BuildContext context) async {
  final user = context.read<UserDataFirebaseCubit>();
  router.goNamed(await firstScreen(
      profileReady: UserAuth.profileReady,
      check: user.doesUserHealthProfileExist));
}

/// Home when the health profile is finished, otherwise the questionnaire. If
/// [check] fails or hangs, home opens because it can show the error and retry.
Future<String> firstScreen(
    {required bool profileReady,
    required Future<bool> Function() check}) async {
  if (profileReady) return MyAppRouteConstants.homeScreen;
  try {
    return await check().timeout(const Duration(seconds: 8))
        ? MyAppRouteConstants.homeScreen
        : MyAppRouteConstants.userHeathProfile;
  } catch (e) {
    logger.e('Could not check the health profile: $e');
    return MyAppRouteConstants.homeScreen;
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
class MyAppRouteConstants {
  static const String initialScreen = '/';
  static const String homeScreen = '/homeScreen';
  static const String userHeathProfile = '/userHeathProfile';
  static const String kFAQ = '/kFAQ';
  static const String chatBotScreen = '/chatBotScreen';
}
