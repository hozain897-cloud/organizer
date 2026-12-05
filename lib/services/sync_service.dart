import 'dart:async';
import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../database/db_helper.dart';
import '../models/department.dart';
import '../models/employee.dart';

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
          _pullAllData();
        }
      } else {
        debugPrint('Сеть потеряна. Работаем оффлайн.');
      }
    });

    _connectivity.checkConnectivity().then((result) {
      isOnline = result.contains(ConnectivityResult.mobile) || result.contains(ConnectivityResult.wifi) || result.contains(ConnectivityResult.ethernet);
      if (isOnline) {
        _processQueue();
        _pullAllData();
      }
    });
  }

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
        
        await _db.removeFromSyncQueue(item['id']);
      } catch (e) {
        debugPrint('Ошибка синхронизации записи ${item['id']}: $e');
        break; 
      }
    }
  }

  Future<void> _pullAllData() async {
    try {
      // 1. Скачиваем задачи
      final cloudTasks = await Supabase.instance.client.from('tasks').select();
      
      // 2. Скачиваем категории
      final cloudCats = await Supabase.instance.client.from('categories').select();
      final catNames = cloudCats.map((json) => json['name'] as String).toList();
      await _db.replaceAllCategories(catNames);

      // 3. Скачиваем отделы и сотрудников
      final cloudDeps = await Supabase.instance.client.from('departments').select();
      final deps = cloudDeps.map((json) => Department(id: json['id'], name: json['name'])).toList();
      await _db.replaceAllDepartments(deps);

      final cloudEmps = await Supabase.instance.client.from('employees').select();
      final emps = cloudEmps.map((json) => Employee(id: json['id'], name: json['name'], position: json['position'] ?? '', departmentId: json['department_id'])).toList();
      await _db.replaceAllEmployees(emps);

      // 4. СКАЧИВАЕМ ПОДЗАДАЧИ
      final cloudSubtasks = await Supabase.instance.client.from('subtasks').select();
      await _db.replaceAllSubtasks(cloudSubtasks);

      debugPrint('Данные из облака успешно обновлены (задачи, категории, команда, подзадачи).');
    } catch (e) {
      debugPrint('Ошибка скачивания данных: $e');
    }
  }
}