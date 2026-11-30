import 'package:flutter/material.dart';
import '../services/update_service.dart';

final ValueNotifier<ThemeMode> themeNotifier = ValueNotifier(ThemeMode.system);
final ValueNotifier<Color> colorNotifier = ValueNotifier(Colors.indigo);

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final List<Color> _colors = [
    Colors.indigo,
    Colors.blue,
    Colors.green,
    Colors.orange,
    Colors.red,
    Colors.purple,
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Настройки'),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
      ),
      body: ListView(
        children: [
          const Padding(
            padding: EdgeInsets.all(16.0),
            child: Text(
              'Тема оформления',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.brightness_6),
            title: const Text('Системная тема'),
            trailing: Radio<ThemeMode>(
              value: ThemeMode.system,
              groupValue: themeNotifier.value,
              onChanged: (ThemeMode? value) {
                setState(() => themeNotifier.value = value!);
              },
            ),
          ),
          ListTile(
            leading: const Icon(Icons.light_mode),
            title: const Text('Светлая тема'),
            trailing: Radio<ThemeMode>(
              value: ThemeMode.light,
              groupValue: themeNotifier.value,
              onChanged: (ThemeMode? value) {
                setState(() => themeNotifier.value = value!);
              },
            ),
          ),
          ListTile(
            leading: const Icon(Icons.dark_mode),
            title: const Text('Темная тема'),
            trailing: Radio<ThemeMode>(
              value: ThemeMode.dark,
              groupValue: themeNotifier.value,
              onChanged: (ThemeMode? value) {
                setState(() => themeNotifier.value = value!);
              },
            ),
          ),
          const Divider(),
          const Padding(
            padding: EdgeInsets.all(16.0),
            child: Text(
              'Основной цвет',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: _colors.map((color) {
                final isSelected = colorNotifier.value == color;
                return GestureDetector(
                  onTap: () {
                    setState(() => colorNotifier.value = color);
                  },
                  child: Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isSelected ? Colors.white : Colors.transparent,
                        width: 3,
                      ),
                      boxShadow: [
                        if (isSelected)
                          const BoxShadow(
                            color: Colors.black26,
                            blurRadius: 4,
                            spreadRadius: 2,
                          ),
                      ],
                    ),
                    child: isSelected
                        ? const Icon(Icons.check, color: Colors.white)
                        : null,
                  ),
                );
              }).toList(),
            ),
          ),
          const Divider(),
          const Padding(
            padding: EdgeInsets.all(16.0),
            child: Text(
              'О приложении',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
          // --- НОВАЯ КНОПКА ПРОВЕРКИ ОБНОВЛЕНИЙ ---
          ListTile(
            leading: const Icon(Icons.system_update, color: Colors.green),
            title: const Text('Проверить обновления'),
            subtitle: const Text('Узнать, вышла ли новая версия'),
            onTap: () {
              // Вызываем сервис с параметром true, чтобы показать сообщение, если версия актуальна
              UpdateService.checkForUpdates(context, showNoUpdateMessage: true);
            },
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('Версия приложения'),
            subtitle: const Text('1.0.0 (Projecto Clone)'),
          ),
        ],
      ),
    );
  }
}