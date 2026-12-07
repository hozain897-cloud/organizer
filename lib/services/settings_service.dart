import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final ValueNotifier<ThemeMode> themeNotifier = ValueNotifier(ThemeMode.system);
final ValueNotifier<Color> colorNotifier = ValueNotifier(Colors.indigo);

const List<Color> kAppColors = [
  Colors.indigo,
  Colors.blue,
  Colors.green,
  Colors.orange,
  Colors.red,
  Colors.purple,
];

class SettingsService {
  static final SettingsService instance = SettingsService._();
  SettingsService._();

  StreamSubscription<List<Map<String, dynamic>>>? _subscription;
  bool _syncing = false;

  // Загрузка из локального кэша (мгновенно)
  Future<void> loadFromCache() async {
    final prefs = await SharedPreferences.getInstance();
    final themeName = prefs.getString('theme_mode') ?? 'system';
    final colorIdx = prefs.getInt('color_index') ?? 0;

    themeNotifier.value = ThemeMode.values.firstWhere(
      (e) => e.name == themeName, orElse: () => ThemeMode.system);
    colorNotifier.value = kAppColors[colorIdx.clamp(0, kAppColors.length - 1)];
  }

  // Загрузка из облака + подписка на Realtime
  Future<void> loadFromCloud() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;

    try {
      final row = await Supabase.instance.client
          .from('user_settings')
          .select()
          .eq('user_id', userId)
          .maybeSingle();

      if (row != null) {
        final themeStr = row['theme_mode'] as String? ?? 'system';
        final colorIdx = row['color_index'] as int? ?? 0;

        themeNotifier.value = ThemeMode.values.firstWhere(
          (e) => e.name == themeStr, orElse: () => ThemeMode.system);
        colorNotifier.value = kAppColors[colorIdx.clamp(0, kAppColors.length - 1)];

        await _saveToCache();
      } else {
        // Первый вход — создаём дефолтные настройки
        await Supabase.instance.client.from('user_settings').insert({
          'user_id': userId,
          'theme_mode': themeNotifier.value.name,
          'color_index': kAppColors.indexOf(colorNotifier.value).clamp(0, kAppColors.length - 1),
        });
      }
    } catch (e) {
      debugPrint('Settings cloud load error: $e');
    }

    _subscribe();
  }

  void _subscribe() {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;

    _subscription?.cancel();
    _subscription = Supabase.instance.client
        .from('user_settings')
        .stream(primaryKey: ['user_id'])
        .eq('user_id', userId)
        .listen((data) async {
          if (data.isEmpty || _syncing) return;
          final row = data.first;
          final themeStr = row['theme_mode'] as String? ?? 'system';
          final colorIdx = row['color_index'] as int? ?? 0;

          themeNotifier.value = ThemeMode.values.firstWhere(
            (e) => e.name == themeStr, orElse: () => ThemeMode.system);
          colorNotifier.value = kAppColors[colorIdx.clamp(0, kAppColors.length - 1)];
          await _saveToCache();
        });
  }

  Future<void> saveTheme(ThemeMode mode) async {
    themeNotifier.value = mode;
    await _saveToCache();
    await _pushToCloud();
  }

  Future<void> saveColor(Color color) async {
    colorNotifier.value = color;
    await _saveToCache();
    await _pushToCloud();
  }

  Future<void> _saveToCache() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('theme_mode', themeNotifier.value.name);
    await prefs.setInt('color_index', kAppColors.indexOf(colorNotifier.value).clamp(0, kAppColors.length - 1));
  }

  Future<void> _pushToCloud() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;

    _syncing = true;
    try {
      await Supabase.instance.client.from('user_settings').upsert({
        'user_id': userId,
        'theme_mode': themeNotifier.value.name,
        'color_index': kAppColors.indexOf(colorNotifier.value).clamp(0, kAppColors.length - 1),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (e) {
      debugPrint('Settings cloud save error: $e');
    } finally {
      _syncing = false;
    }
  }

  void dispose() {
    _subscription?.cancel();
  }
}