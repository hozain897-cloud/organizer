import 'package:flutter/material.dart';
import 'task_list_screen.dart';
import 'note_list_screen.dart';
import 'settings_screen.dart';
import '../services/update_service.dart'; // Импортируем сервис

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;

  final List<Widget> _screens = const [
    TaskListScreen(),
    NoteListScreen(),
    SettingsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    // Проверяем обновления через 1 секунду после открытия экрана, 
    // чтобы не мешать загрузке интерфейса
    Future.delayed(const Duration(seconds: 1), () {
      if (mounted) {
        UpdateService.checkForUpdates(context);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _screens[_currentIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) {
          setState(() => _currentIndex = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.check_circle_outline),
            selectedIcon: Icon(Icons.check_circle),
            label: 'Задачи',
          ),
          NavigationDestination(
            icon: Icon(Icons.note_outlined),
            selectedIcon: Icon(Icons.note),
            label: 'Заметки',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Настройки',
          ),
        ],
      ),
    );
  }
}