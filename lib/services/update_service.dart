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
      
      debugPrint('========== ПРОВЕРКА ОБНОВЛЕНИЙ ==========');
      debugPrint('Текущая версия приложения: $currentVersion');

      // 2. Получаем последнюю версию из Supabase
      final response = await Supabase.instance.client
          .from('app_versions')
          .select()
          .order('id', ascending: false)
          .limit(1)
          .maybeSingle();

      if (response == null) {
        debugPrint('Таблица app_versions пуста. Нет данных для обновления.');
        return;
      }

      debugPrint('Ответ от Supabase: $response');
      
      final latestVersion = Version.parse(response['version'].toString());
      final downloadUrl = response['download_url'];
      final releaseNotes = response['release_notes'] ?? 'Нет описания обновлений';

      debugPrint('Версия в облаке: $latestVersion');

      // 3. Сравниваем версии
      if (latestVersion > currentVersion) {
        debugPrint('ДОСТУПНО ОБНОВЛЕНИЕ! Показываем окно.');
        if (context.mounted) {
          _showUpdateDialog(context, latestVersion.toString(), releaseNotes, downloadUrl);
        }
      } else {
        debugPrint('Обновлений нет. Версии равны или текущая новее.');
      }
      debugPrint('==========================================');
      
    } catch (e) {
      debugPrint('ОШИБКА ПРОВЕРКИ ОБНОВЛЕНИЙ: $e');
    }
  }

  static void _showUpdateDialog(
      BuildContext context, String newVersion, String notes, String url) {
    showDialog(
      context: context,
      barrierDismissible: false,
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