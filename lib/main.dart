import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'screens/main_screen.dart';
import 'screens/settings_screen.dart'; // Импортируем переменные темы

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  await Supabase.initialize(
    url: 'https://dayxlubknzkeizrfxjri.supabase.co',
    anonKey: 'sb_publishable_FvF70-1_PFd_MuxoXiSaTA_Pk1lAEip', // <-- ВСТАВЬТЕ ВАШ КЛЮЧ СЮДА
  );
  
  runApp(const OrganizerApp());
}

class OrganizerApp extends StatelessWidget {
  const OrganizerApp({super.key});

  @override
  Widget build(BuildContext context) {
    // ValueListenableBuilder следит за изменениями цвета и темы
    return ValueListenableBuilder<Color>(
      valueListenable: colorNotifier,
      builder: (context, currentColor, _) {
        return ValueListenableBuilder<ThemeMode>(
          valueListenable: themeNotifier,
          builder: (context, currentThemeMode, _) {
            return MaterialApp(
              title: 'Органайзер',
              debugShowCheckedModeBanner: false,
              theme: ThemeData(
                colorScheme: ColorScheme.fromSeed(
                  seedColor: currentColor, // Берем выбранный цвет
                  brightness: Brightness.light,
                ),
                useMaterial3: true,
              ),
              darkTheme: ThemeData(
                colorScheme: ColorScheme.fromSeed(
                  seedColor: currentColor,
                  brightness: Brightness.dark,
                ),
                useMaterial3: true,
              ),
              themeMode: currentThemeMode, // Применяем выбранную тему
              home: const MainScreen(),
            );
          },
        );
      },
    );
  }
}