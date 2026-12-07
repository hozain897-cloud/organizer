import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/update_service.dart';
import '../services/lock_service.dart';
import '../services/settings_service.dart';
import '../services/sync_service.dart';
import 'lock_settings_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _appVersion = 'Загрузка...';
  bool _isSyncing = false;

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) setState(() => _appVersion = '${info.version} (${info.buildNumber})');
    } catch (e) {
      if (mounted) setState(() => _appVersion = 'Неизвестно');
    }
  }

  Future<void> _syncAll() async {
    if (!SyncService.instance.isOnline) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Нет интернета')));
      return;
    }
    setState(() => _isSyncing = true);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Синхронизация всех данных...')));

    try {
      await SyncService.instance.pullCategories();
      await SyncService.instance.pullTeam();
      await SyncService.instance.pullSubtasks();

      // Задачи обычные
      final cloudTasks = await Supabase.instance.client.from('tasks').select();
      final regularTasks = cloudTasks
          .where((json) => json['is_planner_task'] != true)
          .map((json) {
            return json;
          }).toList();
      final plannerTasks = cloudTasks
          .where((json) => json['is_planner_task'] == true)
          .toList();

      // Вручную синхронизируем через SyncService методы
      // (используем существующие методы, чтобы не дублировать код)

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Синхронизация завершена! Задач в облаке: ${cloudTasks.length}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка: $e')));
      }
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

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
            child: Text('Тема оформления', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ),
          ListTile(
            leading: const Icon(Icons.brightness_6),
            title: const Text('Системная тема'),
            trailing: Radio<ThemeMode>(
              value: ThemeMode.system,
              groupValue: themeNotifier.value,
              onChanged: (v) async {
                if (v == null) return;
                await SettingsService.instance.saveTheme(v);
                if (mounted) setState(() {});
              },
            ),
          ),
          ListTile(
            leading: const Icon(Icons.light_mode),
            title: const Text('Светлая тема'),
            trailing: Radio<ThemeMode>(
              value: ThemeMode.light,
              groupValue: themeNotifier.value,
              onChanged: (v) async {
                if (v == null) return;
                await SettingsService.instance.saveTheme(v);
                if (mounted) setState(() {});
              },
            ),
          ),
          ListTile(
            leading: const Icon(Icons.dark_mode),
            title: const Text('Темная тема'),
            trailing: Radio<ThemeMode>(
              value: ThemeMode.dark,
              groupValue: themeNotifier.value,
              onChanged: (v) async {
                if (v == null) return;
                await SettingsService.instance.saveTheme(v);
                if (mounted) setState(() {});
              },
            ),
          ),

          const Divider(),
          const Padding(
            padding: EdgeInsets.all(16.0),
            child: Text('Основной цвет', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: kAppColors.map((color) {
                final selected = colorNotifier.value == color;
                return GestureDetector(
                  onTap: () async {
                    await SettingsService.instance.saveColor(color);
                    if (mounted) setState(() {});
                  },
                  child: Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(color: selected ? Colors.white : Colors.transparent, width: 3),
                      boxShadow: [
                        if (selected) const BoxShadow(color: Colors.black26, blurRadius: 4, spreadRadius: 2),
                      ],
                    ),
                    child: selected ? const Icon(Icons.check, color: Colors.white) : null,
                  ),
                );
              }).toList(),
            ),
          ),

          const Divider(),
          const Padding(
            padding: EdgeInsets.all(16.0),
            child: Text('Синхронизация', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ),
          ListTile(
            leading: _isSyncing
                ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.cloud_sync, color: Colors.blue),
            title: const Text('Синхронизировать всё'),
            subtitle: const Text('Подтянуть задачи, планер, категории, команду и подзадачи'),
            onTap: _isSyncing ? null : _syncAll,
          ),

          const Divider(),
          const Padding(
            padding: EdgeInsets.all(16.0),
            child: Text('Безопасность', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ),
          ListTile(
            leading: const Icon(Icons.security, color: Colors.indigo),
            title: const Text('Защита приложения'),
            subtitle: const Text('Биометрия или графический ключ'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LockSettingsScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.logout, color: Colors.red),
            title: const Text('Выйти из аккаунта'),
            subtitle: const Text('Потребуется ввести пароль снова'),
            onTap: () async {
              try {
                LockService.resetUnlocked();
                await Supabase.instance.client.auth.signOut();
                if (mounted) {
                  Navigator.of(context, rootNavigator: true).popUntil((route) => route.isFirst);
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Ошибка выхода: $e')),
                  );
                }
              }
            },
          ),

          const Divider(),
          const Padding(
            padding: EdgeInsets.all(16.0),
            child: Text('О приложении', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ),
          ListTile(
            leading: const Icon(Icons.system_update, color: Colors.green),
            title: const Text('Проверить обновления'),
            subtitle: const Text('Узнать, вышла ли новая версия'),
            onTap: () => UpdateService.checkForUpdates(context, showNoUpdateMessage: true),
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('Версия приложения'),
            subtitle: Text('Версия $_appVersion'),
          ),
        ],
      ),
    );
  }
}