import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'screens/main_screen.dart';
import 'screens/auth_screen.dart'; // Импортируем новый экран

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: 'https://dayxlubknzkeizrfxjri.supabase.co',
    anonKey: 'sb_publishable_FvF70-1_PFd_MuxoXiSaTA_Pk1lAEip', // <-- ВСТАВЬТЕ ВАШ КЛЮЧ
  );
  runApp(const OrganizerApp());
}

class OrganizerApp extends StatelessWidget {
  const OrganizerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Органайзер',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(useMaterial3: true, colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo)),
      home: const AuthGate(), // <-- Используем AuthGate
    );
  }
}

// Этот виджет решает, что показывать: экран входа или приложение
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        // Пока проверяем состояние — показываем загрузку
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        
        // Если есть активная сессия — показываем основное приложение
        if (snapshot.hasData && snapshot.data!.session != null) {
          return const MainScreen();
        }
        
        // Если сессии нет — показываем экран входа
        return const AuthScreen();
      },
    );
  }
}