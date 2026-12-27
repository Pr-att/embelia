import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:embelia/app/router.dart';
import 'package:embelia/core/bloom.dart';
import 'package:embelia/core/local_storage.dart';
import 'package:embelia/features/account/account_cubit.dart';
import 'package:embelia/features/account/auth_service.dart';
import 'package:embelia/features/account/sign_in_cubit.dart';
import 'package:embelia/features/assistant/chat_cubit.dart';
import 'package:embelia/features/assistant/gemini.dart';
import 'package:embelia/features/assistant/open_ai.dart';
import 'package:embelia/features/assistant/secrets.dart';
import 'package:embelia/features/health/phone_health.dart';
import 'package:embelia/features/help/faq_search.dart';
import 'package:embelia/features/help/help_cubit.dart';
import 'package:embelia/features/post/flower_post.dart';
import 'package:embelia/features/reminders/reminder_service.dart';
import 'package:embelia/features/user/user_cubit.dart';
import 'package:embelia/features/user/user_repository.dart';
import 'package:embelia/firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = await LocalStorage.open();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const ['Plus Jakarta Sans'],
        await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  // Every service is made here, once, and handed to whatever needs it.
  runApp(
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: storage),
        RepositoryProvider(create: (_) => AuthService(storage)),
        RepositoryProvider(create: (_) => UserRepository()),
        RepositoryProvider(create: (c) => FlowerPost(c.read())),
        RepositoryProvider(create: (_) => PhoneHealth(storage)),
        RepositoryProvider(create: (_) => ReminderService(storage)),
        RepositoryProvider(create: (c) => OpenAi(storage, c.read())),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => HelpCubit(FaqSearch.instance)),
          BlocProvider(create: (c) => UserCubit(c.read(), c.read())),
          BlocProvider(create: (c) => SignInCubit(c.read())),
          BlocProvider(
            create: (c) => ChatCubit(
                gemini: Gemini(apiKey),
                openAi: c.read(),
                users: c.read(),
                auth: c.read()),
          ),
          // Below ChatCubit, which it clears on sign-out.
          BlocProvider(
            create: (c) => AccountCubit(
                auth: c.read(),
                users: c.read(),
                post: c.read(),
                reminders: c.read(),
                openAi: c.read(),
                chat: c.read()),
          ),
        ],
        child: const MyApp(),
      ),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Embelia',
      theme: Bloom.theme,
      // Every screen opens on a pale colour block, so status icons are dark.
      builder: (_, child) => AnnotatedRegion(
          // Android's navigation bar would be black by default.
          value: SystemUiOverlayStyle.dark.copyWith(
              systemNavigationBarColor: Colors.white,
              systemNavigationBarIconBrightness: Brightness.dark),
          child: child!),
      debugShowCheckedModeBanner: false,
      routerConfig: router,
    );
  }
}
