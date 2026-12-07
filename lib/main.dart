import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'screens/main_screen.dart';
import 'screens/auth_screen.dart';
import 'screens/lock_screen.dart';
import 'services/sync_service.dart';
import 'services/lock_service.dart';
import 'services/settings_service.dart'; // <-- новый импорт

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: 'https://dayxlubknzkeizrfxjri.supabase.co',
    anonKey: 'sb_publishable_FvF70-1_PFd_MuxoXiSaTA_Pk1lAEip', // <-- ВАШ КЛЮЧ
  );
  SyncService.instance.init();
  await SettingsService.instance.loadFromCache(); // <-- грузим кэш до запуска
  runApp(const OrganizerApp());
}

class OrganizerApp extends StatelessWidget {
  const OrganizerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Color>(
      valueListenable: colorNotifier,
      builder: (context, currentColor, _) {
        return ValueListenableBuilder<ThemeMode>(
          valueListenable: themeNotifier,
          builder: (context, currentThemeMode, _) {
            return MaterialApp(
              title: 'Органайзер',
              debugShowCheckedModeBanner: false,
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: const [Locale('ru', 'RU'), Locale('en', 'US')],
              locale: const Locale('ru', 'RU'),
              theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: currentColor, brightness: Brightness.light), useMaterial3: true),
              darkTheme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: currentColor, brightness: Brightness.dark), useMaterial3: true),
              themeMode: currentThemeMode,
              home: const AuthGate(),
            );
          },
        );
      },
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snapshot.hasData && snapshot.data!.session != null) {
          return const LockGate();
        }
        return const AuthScreen();
      },
    );
  }
}

class LockGate extends StatefulWidget {
  const LockGate({super.key});

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> {
  bool? _needsLock;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    // Загружаем настройки из облака при наличии сессии
    SettingsService.instance.loadFromCloud();

    final method = await LockService.instance.getMethod();
    if (mounted) {
      setState(() => _needsLock = method != LockMethod.none && !LockService.isUnlocked);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_needsLock == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_needsLock!) return const LockScreen();
    return const MainScreen();
  }
}