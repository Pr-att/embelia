import 'package:embelia/localStorage/local_storage.dart';
import 'package:embelia/routes/router.dart';
import 'package:embelia/screens/InitialScreen/auth_init_cubit.dart';
import 'package:embelia/screens/faq/faq_provider_cubit.dart';
import 'package:embelia/screens/homeScreen/auth_cubit.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:provider/provider.dart';
import 'firebase_options.dart';
import 'authentication/cubit/user_data_firebase_cubit.dart';
import 'geminiAI/chat_bot_cubit.dart';
import 'ui/bloom.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LocalStorage.init();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const ['Plus Jakarta Sans'],
        await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => LocalStorage(),
        ),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider(
            create: (_) => FaqProviderCubit(),
          ),
          BlocProvider(
            create: (_) => UserDataFirebaseCubit(),
          ),
          BlocProvider(
            create: (_) => AuthCubit(),
          ),
          BlocProvider(
            create: (_) => AuthInitCubit(),
          ),
          BlocProvider(create: (_) => ChatBotCubit()),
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
      builder: (_, child) =>
          AnnotatedRegion(value: SystemUiOverlayStyle.dark, child: child!),
      debugShowCheckedModeBanner: false,
      routerConfig: router,
    );
  }
}
