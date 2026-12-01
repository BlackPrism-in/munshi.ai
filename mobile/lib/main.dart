import 'package:flutter/material.dart';

import 'api.dart';
import 'app_lock.dart';
import 'i18n.dart';
import 'screens/home.dart';
import 'screens/login.dart';
import 'screens/onboarding.dart';
import 'store.dart';
import 'sync.dart';

final store = Store();

const brand = Color(0xFF0F5132);
const red = Color(0xFFC0392B);
const green = Color(0xFF157347);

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
    final scheme = ColorScheme.fromSeed(seedColor: brand, primary: brand);
    return MaterialApp(
      title: 'Munshi',
      debugShowCheckedModeBanner: false,
      builder: (context, child) => LockGate(child: child ?? const SizedBox.shrink()),
      theme: ThemeData(
        colorScheme: scheme,
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF6F7F4),
        appBarTheme: const AppBarTheme(backgroundColor: brand, foregroundColor: Colors.white),
        cardTheme: const CardThemeData(color: Colors.white, elevation: 0.5, margin: EdgeInsets.zero),
        inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder(), isDense: true),
      ),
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
