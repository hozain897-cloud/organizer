import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:version/version.dart';

class UpdateService {
  static Future<void> checkForUpdates(BuildContext context, {bool showNoUpdateMessage = false}) async {
    if (showNoUpdateMessage && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Проверяем обновления...'), duration: Duration(seconds: 2)),
      );
    }

    try {
      final packageInfo = await PackageInfo.fromPlatform();
      final currentVersion = Version.parse(packageInfo.version);
      
      debugPrint('=== ПРОВЕРКА ОБНОВЛЕНИЙ ===');
      debugPrint('Текущая версия (из pubspec.yaml): ${packageInfo.version}');
      
      final response = await Supabase.instance.client
          .from('app_versions')
          .select()
          .order('id', ascending: false)
          .limit(1)
          .maybeSingle();

      if (response == null) {
        debugPrint('В таблице app_versions нет записей');
        return;
      }

      final latestVersion = Version.parse(response['version']);
      final downloadUrl = response['download_url'];
      final releaseNotes = response['release_notes'] ?? 'Нет описания обновлений';

      debugPrint('Версия в Supabase: ${response['version']}');
      debugPrint('Сравнение: $currentVersion vs $latestVersion');

      if (latestVersion > currentVersion) {
        debugPrint('ПРЕДЛАГАЕМ ОБНОВЛЕНИЕ');
        if (context.mounted) {
          _showUpdateDialog(context, latestVersion.toString(), releaseNotes, downloadUrl);
        }
      } else {
        debugPrint('ОБНОВЛЕНИЕ НЕ ТРЕБУЕТСЯ');
        if (showNoUpdateMessage && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('У вас установлена последняя версия!')),
          );
        }
      }
    } catch (e) {
      debugPrint('Ошибка проверки обновлений: $e');
      if (showNoUpdateMessage && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка проверки: $e')),
        );
      }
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
                try {
                  // Пытаемся запустить ссылку напрямую, без проверки canLaunchUrl
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                } catch (e) {
                  // Если не получилось — показываем сообщение
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Не удалось открыть ссылку: $e'),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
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