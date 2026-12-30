import 'package:flutter/material.dart';
import 'package:fourteen_november/theme/app_theme.dart';
import 'package:fourteen_november/features/splash/splash.dart';
import 'package:fourteen_november/core/router/app_router.dart';
import 'package:fourteen_november/core/bootstrap/app_initializer.dart';
import 'package:fourteen_november/features/habits/data/habit_repository.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initialize();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_initialized && state == AppLifecycleState.resumed) {
      HabitRepository.current()?.reschedule();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_initialized) {
      return MaterialApp(
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: ThemeMode.system,
        debugShowCheckedModeBanner: false,
        home: SplashScreen(),
      );
    }

    return MaterialApp.router(
      title: '14 November',
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      debugShowCheckedModeBanner: false,
      routerConfig: appRouter,
    );
  }

  Future<void> _initialize() async {
    while (true) {
      try {
        await AppInitializer.init();
        HabitRepository.current()?.reschedule();

        if (!mounted) return;

        setState(() {
          _initialized = true;
        });

        return;
      } catch (e) {
        debugPrint(e.toString());

        await Future.delayed(const Duration(seconds: 2));
      }
    }
  }
}
