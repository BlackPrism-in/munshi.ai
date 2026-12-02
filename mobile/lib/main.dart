import 'package:flutter/material.dart';

import 'api.dart';
import 'app_lock.dart';
import 'i18n.dart';
import 'screens/home.dart';
import 'screens/login.dart';
import 'screens/onboarding.dart';
import 'store.dart';
import 'sync.dart';
import 'theme.dart';

export 'theme.dart';

final store = Store();


Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await loadI18n();
  await store.load();
  await appLock.load();
  Api.token = store.token;
  runApp(const MunshiApp());
  cloud.start(); // background: pull + merge the cloud backup, then keep it updated

}

class MunshiApp extends StatelessWidget {
  const MunshiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Munshi',
      debugShowCheckedModeBanner: false,
      builder: (context, child) => LockGate(child: child ?? const SizedBox.shrink()),
      // "Calm paper": same tokens as the web app, following the phone's light/dark setting
      theme: munshiTheme(Brightness.light),
      darkTheme: munshiTheme(Brightness.dark),
      themeMode: ThemeMode.system,
      home: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          if (!store.onboarded) return const OnboardingScreen();
          if (store.token == null) return const LoginScreen();
          if (store.shopName.isEmpty) return const SetupScreen();
          return const HomeScreen();
        },
      ),
    );
  }
}
