import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'screens/main_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Инициализация Supabase (вставьте ваши данные сюда)
  await Supabase.initialize(
    url: 'https://dayxlubknzkeizrfxjri.supabase.co',       // <-- Вставьте ваш Project URL
    anonKey: 'sb_publishable_FvF70-1_PFd_MuxoXiSaTA_Pk1lAEip',       // <-- Вставьте ваш Publishable key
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
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: const MainScreen(),
    );
  }
}