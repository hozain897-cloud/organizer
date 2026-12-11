import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/update_service.dart';
import '../services/lock_service.dart';
import '../services/settings_service.dart';
import '../services/sync_service.dart';
import '../services/auth_service.dart';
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

  Future<void> _signOut() async {
    // 1. Сбрасываем блокировку
    LockService.resetUnlocked();

    // 2. Показываем индикатор загрузки
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    // 3. Пытаемся выйти из Supabase (с таймаутом)
    try {
      await Supabase.instance.client.auth.signOut().timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          debugPrint('signOut timeout — принудительный выход');
          return Future.value();
        },
      );
    } catch (e) {
      debugPrint('Ошибка signOut: $e');
    }

    // 4. Очищаем локальный кэш (это обновит isLoggedInNotifier)
    await AuthService.instance.clearSession();

    // 5. Закрываем диалог загрузки и возвращаемся к корневому экрану (AuthGate)
    if (mounted) {
      Navigator.of(context, rootNavigator: true).popUntil((route) => route.isFirst);
    }
  }

  Future<void> _syncAll() async {
    if (!SyncService.instance.isOnline) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Нет интернета')));
      return;
    }
    setState(() => _isSyncing = true);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Проверка соединения...')));

    try {
      // 1. Простой тестовый запрос к Supabase
      await Supabase.instance.client.from('app_versions').select('id').limit(1).timeout(const Duration(seconds: 10));
      
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Соединение есть. Синхронизация...')));
      
      // 2. Обновляем сессию
      await Supabase.instance.client.auth.refreshSession().timeout(const Duration(seconds: 10));

      // 3. Запускаем синхронизацию с увеличенным таймаутом (30 секунд)
      await SyncService.instance.pullCategories().timeout(const Duration(seconds: 30));
      await SyncService.instance.pullTeam().timeout(const Duration(seconds: 30));
      await SyncService.instance.pullSubtasks().timeout(const Duration(seconds: 30));
      await SyncService.instance.pullNotes().timeout(const Duration(seconds: 30));

      final userId = AuthService.instance.userId;
      if (userId == null) throw Exception('Пользователь не авторизован');

      final cloudTasks = await Supabase.instance.client
          .from('tasks')
          .select()
          .eq('user_id', userId)
          .timeout(const Duration(seconds: 30));
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Синхронизация завершена! Задач в облаке: ${cloudTasks.length}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('ОШИБКА: $e'), 
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 15),
          ),
        );
      }
      debugPrint('Ошибка синхронизации: $e');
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
            onTap: _signOut,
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