import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../database/db_helper.dart';
import '../models/task.dart';
import '../models/department.dart';
import '../models/employee.dart';
import 'settings_service.dart';
import 'auth_service.dart';

enum SyncTable { tasks, categories, departments, employees, subtasks, notes }

class SyncEvent {
  final SyncTable table;
  SyncEvent(this.table);
}

class SyncService {
  static final SyncService instance = SyncService._init();
  final DbHelper _db = DbHelper.instance;
  final Connectivity _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  StreamSubscription? _tasksStream;
  StreamSubscription? _categoriesStream;
  StreamSubscription? _departmentsStream;
  StreamSubscription? _employeesStream;
  StreamSubscription? _subtasksStream;
  StreamSubscription? _notesStream;

  final _dataChangedController = StreamController<SyncEvent>.broadcast();
  Stream<SyncEvent> get dataChanged => _dataChangedController.stream;

  bool isOnline = true;
  bool _authListenerSetup = false;

  SyncService._init();

  void init() {
    _setupAuthListener();
    if (Supabase.instance.client.auth.currentSession != null) {
      startRealtimeSubscriptions();
    }

    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      isOnline = true;
    }

    _connectivitySubscription = _connectivity.onConnectivityChanged.listen((List<ConnectivityResult> result) {
      bool wasOffline = !isOnline;
      if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        isOnline = true;
      } else {
        isOnline = result.contains(ConnectivityResult.mobile) ||
            result.contains(ConnectivityResult.wifi) ||
            result.contains(ConnectivityResult.ethernet);
      }

      if (isOnline) {
        debugPrint('Сеть доступна. Синхронизация...');
        _processQueue();
        if (wasOffline) {
          _pullAllData();
          SettingsService.instance.loadFromCloud();
        }
      }
    });

    _connectivity.checkConnectivity().then((result) {
      if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        isOnline = true;
      } else {
        isOnline = result.contains(ConnectivityResult.mobile) ||
            result.contains(ConnectivityResult.wifi) ||
            result.contains(ConnectivityResult.ethernet);
      }
      if (isOnline) {
        _processQueue();
        _pullAllData();
      }
    });
  }

  void _setupAuthListener() {
    if (_authListenerSetup) return;
    _authListenerSetup = true;
    Supabase.instance.client.auth.onAuthStateChange.listen((state) {
      if (state.event == AuthChangeEvent.signedIn ||
          state.event == AuthChangeEvent.initialSession) {
        startRealtimeSubscriptions();
      } else if (state.event == AuthChangeEvent.signedOut) {
        stopRealtimeSubscriptions();
      }
    });
  }

  void startRealtimeSubscriptions() {
    stopRealtimeSubscriptions();

    final userId = AuthService.instance.userId;
    if (userId == null) return;

    _tasksStream = Supabase.instance.client
        .from('tasks')
        .stream(primaryKey: ['id'])
        .eq('user_id', userId)
        .listen((data) async {
      if (!isOnline) return;
      final allTasks = data.map((json) => Task(
            id: json['id'],
            title: json['title'] ?? '',
            isCompleted: json['is_completed'] ?? false,
            dueDate: json['due_date'] != null ? DateTime.parse(json['due_date']) : null,
            category: json['category'] ?? '',
            status: json['status'] ?? 0,
            assignee: json['assignee'] ?? '',
            isPlannerTask: json['is_planner_task'] == true,
            createdAt: json['created_at'] != null ? DateTime.parse(json['created_at']) : null,
          )).toList();
      final regular = allTasks.where((t) => !t.isPlannerTask).toList();
      final planner = allTasks.where((t) => t.isPlannerTask).toList();
      await _db.syncTasks(regular, false);
      await _db.syncTasks(planner, true);
      _dataChangedController.add(SyncEvent(SyncTable.tasks));
    });

    _categoriesStream = Supabase.instance.client
        .from('categories')
        .stream(primaryKey: ['id'])
        .eq('user_id', userId)
        .listen((data) async {
      if (!isOnline) return;
      final names = data.map((j) => j['name'] as String? ?? '').where((n) => n.isNotEmpty).toList();
      await _db.replaceAllCategories(names);
      _dataChangedController.add(SyncEvent(SyncTable.categories));
    });

    _departmentsStream = Supabase.instance.client
        .from('departments')
        .stream(primaryKey: ['id'])
        .eq('user_id', userId)
        .listen((data) async {
      if (!isOnline) return;
      final deps = data.map((j) => Department(id: j['id'], name: j['name'] ?? 'Без названия')).toList();
      await _db.replaceAllDepartments(deps);
      _dataChangedController.add(SyncEvent(SyncTable.departments));
    });

    _employeesStream = Supabase.instance.client
        .from('employees')
        .stream(primaryKey: ['id'])
        .eq('user_id', userId)
        .listen((data) async {
      if (!isOnline) return;
      final emps = data
          .map((j) => Employee(
                id: j['id'],
                name: j['name'] ?? 'Без имени',
                position: j['position'] ?? '',
                departmentId: j['department_id'],
              ))
          .toList();
      await _db.replaceAllEmployees(emps);
      _dataChangedController.add(SyncEvent(SyncTable.employees));
    });

    _subtasksStream = Supabase.instance.client
        .from('subtasks')
        .stream(primaryKey: ['id'])
        .eq('user_id', userId)
        .listen((data) async {
      if (!isOnline) return;
      if (data.isEmpty) return;
      await _db.replaceAllSubtasks(data);
      _dataChangedController.add(SyncEvent(SyncTable.subtasks));
    });

    _notesStream = Supabase.instance.client
        .from('notes')
        .stream(primaryKey: ['id'])
        .eq('user_id', userId)
        .listen((data) async {
      if (!isOnline) return;
      if (data.isEmpty) return;
      await _db.replaceAllNotes(data);
      _dataChangedController.add(SyncEvent(SyncTable.notes));
    });
  }

  void stopRealtimeSubscriptions() {
    _tasksStream?.cancel();
    _categoriesStream?.cancel();
    _departmentsStream?.cancel();
    _employeesStream?.cancel();
    _subtasksStream?.cancel();
    _notesStream?.cancel();

    _tasksStream = null;
    _categoriesStream = null;
    _departmentsStream = null;
    _employeesStream = null;
    _subtasksStream = null;
    _notesStream = null;
  }

  Future<void> _processQueue() async {
    if (!isOnline) return;
    final queue = await _db.getSyncQueue();
    if (queue.isEmpty) return;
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
        debugPrint('Ошибка очереди ${item['id']}: $e');
        break;
      }
    }
  }

  Future<void> pullCategories() async {
    if (!isOnline) return;
    try {
      final userId = AuthService.instance.userId;
      if (userId == null) return;
      
      final cloudCats = await Supabase.instance.client
          .from('categories')
          .select()
          .eq('user_id', userId);
      
      final catNames = cloudCats.map((j) => j['name'] as String? ?? '').where((n) => n.isNotEmpty).toList();
      await _db.replaceAllCategories(catNames);
      _dataChangedController.add(SyncEvent(SyncTable.categories));
    } catch (e) {
      debugPrint('pullCategories: $e');
    }
  }

  Future<void> pullTeam() async {
    if (!isOnline) return;
    try {
      final userId = AuthService.instance.userId;
      if (userId == null) return;
      
      final cloudDeps = await Supabase.instance.client
          .from('departments')
          .select()
          .eq('user_id', userId);
      
      final deps = cloudDeps.map((j) => Department(id: j['id'], name: j['name'] ?? 'Без названия')).toList();
      await _db.replaceAllDepartments(deps);
      _dataChangedController.add(SyncEvent(SyncTable.departments));

      final cloudEmps = await Supabase.instance.client
          .from('employees')
          .select()
          .eq('user_id', userId);
      
      final emps = cloudEmps
          .map((j) => Employee(
                id: j['id'],
                name: j['name'] ?? 'Без имени',
                position: j['position'] ?? '',
                departmentId: j['department_id'],
              ))
          .toList();
      await _db.replaceAllEmployees(emps);
      _dataChangedController.add(SyncEvent(SyncTable.employees));
    } catch (e) {
      debugPrint('pullTeam: $e');
    }
  }

  Future<void> pullSubtasks() async {
    if (!isOnline) return;
    try {
      final userId = AuthService.instance.userId;
      if (userId == null) return;
      
      final cloudSubtasks = await Supabase.instance.client
          .from('subtasks')
          .select()
          .eq('user_id', userId);
      
      if (cloudSubtasks.isEmpty) return;
      await _db.replaceAllSubtasks(cloudSubtasks);
      _dataChangedController.add(SyncEvent(SyncTable.subtasks));
    } catch (e) {
      debugPrint('pullSubtasks: $e');
    }
  }

  Future<void> pullNotes() async {
    if (!isOnline) return;
    try {
      final userId = AuthService.instance.userId;
      if (userId == null) return;
      
      final cloudNotes = await Supabase.instance.client
          .from('notes')
          .select()
          .eq('user_id', userId);
      
      if (cloudNotes.isEmpty) return;
      await _db.replaceAllNotes(cloudNotes);
      _dataChangedController.add(SyncEvent(SyncTable.notes));
    } catch (e) {
      debugPrint('pullNotes: $e');
    }
  }

  Future<void> _pullAllData() async {
    try {
      // Принудительно обновляем сессию перед синхронизацией
      await Supabase.instance.client.auth.refreshSession();
      
      final userId = AuthService.instance.userId;
      if (userId == null) return;

      final cloudTasks = await Supabase.instance.client
          .from('tasks')
          .select()
          .eq('user_id', userId);
      
      final allTasks = cloudTasks.map((json) => Task(
            id: json['id'],
            title: json['title'] ?? '',
            isCompleted: json['is_completed'] ?? false,
            dueDate: json['due_date'] != null ? DateTime.parse(json['due_date']) : null,
            category: json['category'] ?? '',
            status: json['status'] ?? 0,
            assignee: json['assignee'] ?? '',
            isPlannerTask: json['is_planner_task'] == true,
            createdAt: json['created_at'] != null ? DateTime.parse(json['created_at']) : null,
          )).toList();
      final regular = allTasks.where((t) => !t.isPlannerTask).toList();
      final planner = allTasks.where((t) => t.isPlannerTask).toList();
      await _db.syncTasks(regular, false);
      await _db.syncTasks(planner, true);
      _dataChangedController.add(SyncEvent(SyncTable.tasks));

      await pullCategories();
      await pullTeam();
      await pullSubtasks();
      await pullNotes();
    } catch (e) {
      debugPrint('Ошибка pullAllData: $e');
    }
  }

  void dispose() {
    _connectivitySubscription?.cancel();
    stopRealtimeSubscriptions();
    _dataChangedController.close();
  }
}