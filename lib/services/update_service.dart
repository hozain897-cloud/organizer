import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:version/version.dart';

class UpdateService {
  static Future<void> checkForUpdates(BuildContext context) async {
    try {
      // 1. Получаем текущую версию приложения
      final packageInfo = await PackageInfo.fromPlatform();
      final currentVersion = Version.parse(packageInfo.version);

      // 2. Получаем последнюю версию из Supabase (берем самую первую запись)
      final response = await Supabase.instance.client
          .from('app_versions')
          .select()
          .order('id', ascending: false)
          .limit(1)
          .maybeSingle();

      if (response == null) return; // Если таблица пуста

      final latestVersion = Version.parse(response['version']);
      final downloadUrl = response['download_url'];
      final releaseNotes = response['release_notes'] ?? 'Нет описания обновлений';

      // 3. Сравниваем версии
      if (latestVersion > currentVersion) {
        // Если есть новая версия, показываем диалоговое окно
        if (context.mounted) {
          _showUpdateDialog(context, latestVersion.toString(), releaseNotes, downloadUrl);
        }
      }
    } catch (e) {
      debugPrint('Ошибка проверки обновлений: $e');
    }
  }

  static void _showUpdateDialog(
      BuildContext context, String newVersion, String notes, String url) {
    showDialog(
      context: context,
      barrierDismissible: false, // Пользователь должен сделать выбор
      builder: (context) {
        return AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.system_update, color: Colors.indigo),
              const SizedBox(width: 8),
              const Text('Доступно обновление!'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Новая версия: $newVersion', style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              const Text('Что нового:'),
              const SizedBox(height: 4),
              Text(notes, style: const TextStyle(color: Colors.grey)),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Позже', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton.icon(
              icon: const Icon(Icons.download),
              label: const Text('Скачать'),
              onPressed: () async {
                final uri = Uri.parse(url);
                if (await canLaunchUrl(uri)) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
                if (context.mounted) Navigator.pop(context);
              },
            ),
          ],
        );
      },
    );
  }
}