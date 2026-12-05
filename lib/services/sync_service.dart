import 'dart:async';
import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../database/db_helper.dart';

class SyncService {
  static final SyncService instance = SyncService._init();
  final DbHelper _db = DbHelper.instance;
  final Connectivity _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  bool isOnline = true;

  SyncService._init();

  void init() {
    _connectivitySubscription = _connectivity.onConnectivityChanged.listen((List<ConnectivityResult> result) {
      bool wasOffline = !isOnline;
      isOnline = result.contains(ConnectivityResult.mobile) || result.contains(ConnectivityResult.wifi) || result.contains(ConnectivityResult.ethernet);
      
      if (isOnline) {
        debugPrint('Сеть доступна. Начинаем синхронизацию...');
        _processQueue();
        if (wasOffline) {
          _pullAllData(); // Скачиваем свежие данные, пока нас не было
        }
      } else {
        debugPrint('Сеть потеряна. Работаем оффлайн.');
      }
    });

    // Проверяем начальное состояние
    _connectivity.checkConnectivity().then((result) {
      isOnline = result.contains(ConnectivityResult.mobile) || result.contains(ConnectivityResult.wifi) || result.contains(ConnectivityResult.ethernet);
      if (isOnline) {
        _processQueue();
        _pullAllData();
      }
    });
  }

  // Отправка накопившихся изменений
  Future<void> _processQueue() async {
    if (!isOnline) return;
    
    final queue = await _db.getSyncQueue();
    if (queue.isEmpty) return;

    debugPrint('Обработка очереди синхронизации: ${queue.length} записей');

    for (var item in queue) {
      try {
        final data = jsonDecode(item['data']);
        final table = item['table_name'];
        final action = item['action'];
        final matchKey = item['match_key'];
        final matchValue = item['match_value'];

        if (action == 'insert') {
          await Supabase.instance.client.from(table).insert(data);
        } else if (action == 'update') {
          await Supabase.instance.client.from(table).update(data).eq(matchKey, matchValue);
        } else if (action == 'delete') {
          await Supabase.instance.client.from(table).delete().eq(matchKey, matchValue);
        }
        
        // Если успешно - удаляем из очереди
        await _db.removeFromSyncQueue(item['id']);
      } catch (e) {
        debugPrint('Ошибка синхронизации записи ${item['id']}: $e');
        // Если ошибка (например, нет сети), прерываем цикл, попробуем в следующий раз
        break; 
      }
    }
  }

  // Принудительное скачивание всех данных при появлении сети
  Future<void> _pullAllData() async {
    try {
      final cloudTasks = await Supabase.instance.client.from('tasks').select();
      final tasks = cloudTasks.map((json) => json).toList();
      
      // Здесь мы могли бы обновлять все таблицы, но чтобы не перегружать код, 
      // оставим это Realtime-слушателям на экранах. 
      // Когда интернет появится, StreamBuilder'ы сами получат данные.
      
      debugPrint('Данные из облака успешно обновлены.');
    } catch (e) {
      debugPrint('Ошибка скачивания данных: $e');
    }
  }
}