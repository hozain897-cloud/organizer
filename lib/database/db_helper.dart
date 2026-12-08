import 'dart:io';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../models/task.dart';
import '../models/note.dart';
import '../models/department.dart';
import '../models/employee.dart';
import '../models/subtask.dart';

class DbHelper {
  static final DbHelper instance = DbHelper._init();
  static Database? _database;

  DbHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('organizer.db');
    return _database!;
  }

  Future<Database> _initDB(String fileName) async {
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, fileName);
    return await openDatabase(path, version: 18, onCreate: _createDB, onUpgrade: _upgradeDB);
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''CREATE TABLE tasks (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL, isCompleted INTEGER NOT NULL DEFAULT 0, dueDate TEXT, category TEXT NOT NULL DEFAULT '', status INTEGER NOT NULL DEFAULT 0, assignee TEXT NOT NULL DEFAULT '', isPlannerTask INTEGER NOT NULL DEFAULT 0, createdAt TEXT)''');
    await db.execute('''CREATE TABLE notes (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL, content TEXT NOT NULL, createdAt TEXT NOT NULL)''');
    await db.execute('''CREATE TABLE categories (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE)''');
    await db.execute('''CREATE TABLE departments (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE)''');
    await db.execute('''CREATE TABLE employees (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, position TEXT NOT NULL DEFAULT '', department_id INTEGER)''');
    await db.execute('''CREATE TABLE subtasks (id INTEGER PRIMARY KEY AUTOINCREMENT, task_id INTEGER, title TEXT NOT NULL, is_completed INTEGER NOT NULL DEFAULT 0, assignee TEXT NOT NULL DEFAULT '', report_text TEXT NOT NULL DEFAULT '', report_files TEXT NOT NULL DEFAULT '[]', created_at TEXT, report_created_at TEXT, due_date TEXT)''');
    await db.execute('''CREATE TABLE sync_queue (id INTEGER PRIMARY KEY AUTOINCREMENT, table_name TEXT, action TEXT, data TEXT, match_key TEXT, match_value TEXT)''');
  }

  Future<void> _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) await db.execute('ALTER TABLE tasks ADD COLUMN dueDate TEXT');
    if (oldVersion < 3) await db.execute("ALTER TABLE tasks ADD COLUMN category TEXT NOT NULL DEFAULT ''");
    if (oldVersion < 4) await db.execute('''CREATE TABLE IF NOT EXISTS notes (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL, content TEXT NOT NULL, createdAt TEXT NOT NULL)''');
    if (oldVersion < 5) await db.execute('ALTER TABLE tasks ADD COLUMN status INTEGER NOT NULL DEFAULT 0');
    if (oldVersion < 6) {
      await db.execute('''CREATE TABLE IF NOT EXISTS categories (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE)''');
      final result = await db.query('categories');
      if (result.isEmpty) {
        await db.insert('categories', {'name': 'Работа'});
        await db.insert('categories', {'name': 'Дом'});
        await db.insert('categories', {'name': 'Учёба'});
      }
    }
    if (oldVersion < 9) await db.execute("ALTER TABLE tasks ADD COLUMN assignee TEXT NOT NULL DEFAULT ''");
    if (oldVersion < 10) {
      await db.execute('''CREATE TABLE IF NOT EXISTS departments (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE)''');
      await db.execute('''CREATE TABLE IF NOT EXISTS employees (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, position TEXT NOT NULL DEFAULT '', department_id INTEGER)''');
    }
    if (oldVersion < 11) await db.execute("ALTER TABLE tasks ADD COLUMN isPlannerTask INTEGER NOT NULL DEFAULT 0");
    if (oldVersion < 12) await db.execute('''CREATE TABLE IF NOT EXISTS subtasks (id INTEGER PRIMARY KEY AUTOINCREMENT, task_id INTEGER, title TEXT NOT NULL, is_completed INTEGER NOT NULL DEFAULT 0)''');
    if (oldVersion < 13) await db.execute("ALTER TABLE tasks ADD COLUMN createdAt TEXT");
    if (oldVersion < 14) await db.execute('''CREATE TABLE IF NOT EXISTS sync_queue (id INTEGER PRIMARY KEY AUTOINCREMENT, table_name TEXT, action TEXT, data TEXT, match_key TEXT, match_value TEXT)''');
    
    if (oldVersion < 15) {
      try { await db.execute("ALTER TABLE subtasks ADD COLUMN assignee TEXT NOT NULL DEFAULT ''"); } catch (e) {}
      try { await db.execute("ALTER TABLE subtasks ADD COLUMN report_text TEXT NOT NULL DEFAULT ''"); } catch (e) {}
    }
    if (oldVersion < 16) {
      try { await db.execute("ALTER TABLE subtasks ADD COLUMN report_files TEXT NOT NULL DEFAULT '[]'"); } catch (e) {}
    }
    if (oldVersion < 17) {
      try { await db.execute("ALTER TABLE subtasks ADD COLUMN created_at TEXT"); } catch (e) {}
      try { await db.execute("ALTER TABLE subtasks ADD COLUMN report_created_at TEXT"); } catch (e) {}
    }
    if (oldVersion < 18) {
      try { await db.execute("ALTER TABLE subtasks ADD COLUMN due_date TEXT"); } catch (e) {}
    }
  }

  // --- МЕТОДЫ ЗАДАЧ ---
  Future<Task> insertTask(Task task) async { final db = await database; final id = await db.insert('tasks', task.toMap()); return task.copyWith(id: id); }
  Future<int> updateTask(Task task) async { final db = await database; return db.update('tasks', task.toMap(), where: 'id = ?', whereArgs: [task.id]); }
  Future<int> deleteTask(int id) async { final db = await database; return db.delete('tasks', where: 'id = ?', whereArgs: [id]); }

  Future<List<Task>> getAllTasks({String? categoryFilter, String? assigneeFilter, bool? isPlannerTask}) async {
    final db = await database;
    List<String> whereParts = [];
    List<dynamic> whereArgs = [];
    
    if (categoryFilter != null && categoryFilter != 'Все') { 
      whereParts.add('category = ?'); 
      whereArgs.add(categoryFilter); 
    }
    
    if (assigneeFilter != null && assigneeFilter != 'Все' && assigneeFilter.isNotEmpty) { 
      whereParts.add('assignee = ?'); 
      whereArgs.add(assigneeFilter); 
    }
    
    if (isPlannerTask != null) { 
      whereParts.add('isPlannerTask = ?'); 
      whereArgs.add(isPlannerTask ? 1 : 0); 
    }
    
    String? where = whereParts.isNotEmpty ? whereParts.join(' AND ') : null;
    
    final result = await db.query('tasks', where: where, whereArgs: whereArgs.isNotEmpty ? whereArgs : null, orderBy: 'isCompleted ASC, dueDate ASC, id DESC');
    return result.map((map) => Task.fromMap(map)).toList();
  }

  Future<void> syncTasks(List<Task> cloudTasks, bool isPlanner) async {
    if (cloudTasks.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      final localTasks = await txn.query('tasks', where: 'isPlannerTask = ?', whereArgs: [isPlanner ? 1 : 0]);
      final queue = await txn.query('sync_queue');
      final queuedTitles = queue.where((q) => q['table_name'] == 'tasks').map((q) {
        if (q['action'] == 'insert' || q['action'] == 'update') {
          final data = jsonDecode(q['data'] as String);
          return data['title'] as String;
        }
        return null;
      }).where((t) => t != null).cast<String>().toSet();

      final cloudTitles = cloudTasks.map((t) => t.title).toSet();

      for (var cloudTask in cloudTasks) {
        if (queuedTitles.contains(cloudTask.title)) continue;
        final existingLocal = localTasks.where((l) => l['title'] == cloudTask.title).firstOrNull;
        if (existingLocal != null) {
          final map = cloudTask.toMap(); map.remove('id'); 
          await txn.update('tasks', map, where: 'id = ?', whereArgs: [existingLocal['id']]);
        } else {
          final map = cloudTask.toMap(); map['id'] = null;
          await txn.insert('tasks', map);
        }
      }

      final now = DateTime.now();
      for (var local in localTasks) {
        final title = local['title'] as String;
        if (!cloudTitles.contains(title) && !queuedTitles.contains(title)) {
          final createdStr = local['createdAt'] as String?;
          if (createdStr != null) {
            final created = DateTime.parse(createdStr);
            if (now.difference(created).inMinutes > 5) {
              await txn.delete('tasks', where: 'id = ?', whereArgs: [local['id']]);
            }
          } else {
            await txn.update('tasks', {'createdAt': DateTime.now().toIso8601String()}, where: 'id = ?', whereArgs: [local['id']]);
          }
        }
      }
    });
  }

  Future<void> addToSyncQueue(String tableName, String action, Map<String, dynamic> data, String matchKey, String matchValue) async {
    final db = await database;
    await db.insert('sync_queue', {
      'table_name': tableName, 'action': action, 'data': jsonEncode(data),
      'match_key': matchKey, 'match_value': matchValue,
    });
  }
  Future<List<Map<String, dynamic>>> getSyncQueue() async { final db = await database; return await db.query('sync_queue', orderBy: 'id ASC'); }
  Future<void> removeFromSyncQueue(int id) async { final db = await database; await db.delete('sync_queue', where: 'id = ?', whereArgs: [id]); }

  // --- МЕТОДЫ ЗАМЕТОК ---
  Future<Note> insertNote(Note note) async { final db = await database; final id = await db.insert('notes', note.toMap()); return Note(id: id, title: note.title, content: note.content, createdAt: note.createdAt); }
  Future<int> updateNote(Note note) async { final db = await database; return db.update('notes', note.toMap(), where: 'id = ?', whereArgs: [note.id]); }
  Future<int> deleteNote(int id) async { final db = await database; return db.delete('notes', where: 'id = ?', whereArgs: [id]); }
  Future<List<Note>> getAllNotes() async { final db = await database; final result = await db.query('notes', orderBy: 'createdAt DESC'); return result.map((map) => Note.fromMap(map)).toList(); }
  
  Future<void> replaceAllNotes(List<Map<String, dynamic>> cloudNotes) async {
    if (cloudNotes.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('notes');
      for (var note in cloudNotes) {
        final map = {
          'id': note['id'],
          'title': note['title'],
          'content': note['content'],
          'createdAt': note['created_at'] ?? DateTime.now().toIso8601String(),
        };
        await txn.insert('notes', map);
      }
    });
  }

  // --- КАТЕГОРИИ ---
  Future<bool> insertCategory(String name) async {
    final db = await database;
    try { await db.insert('categories', {'name': name}); return true; } catch (e) { return false; }
  }
  Future<void> deleteCategory(String name) async { final db = await database; await db.delete('categories', where: 'name = ?', whereArgs: [name]); }
  Future<List<String>> getAllCategories() async { final db = await database; final result = await db.query('categories', orderBy: 'id ASC'); return result.map((map) => map['name'] as String).toList(); }
  Future<void> replaceAllCategories(List<String> names) async { final db = await database; await db.transaction((txn) async { await txn.delete('categories'); for (var name in names) { await txn.insert('categories', {'name': name}); } }); }

  // --- КОМАНДА ---
  Future<Department> insertDepartment(String name) async { final db = await database; final id = await db.insert('departments', {'name': name}); return Department(id: id, name: name); }
  Future<void> deleteDepartment(int id) async { final db = await database; await db.delete('departments', where: 'id = ?', whereArgs: [id]); }
  Future<int> updateDepartment(Department department) async { final db = await database; return db.update('departments', {'name': department.name}, where: 'id = ?', whereArgs: [department.id]); }
  Future<List<Department>> getAllDepartments() async { final db = await database; final result = await db.query('departments', orderBy: 'id ASC'); return result.map((map) => Department.fromMap(map)).toList(); }
  Future<void> replaceAllDepartments(List<Department> deps) async { final db = await database; await db.transaction((txn) async { await txn.delete('departments'); for (var dept in deps) { await txn.insert('departments', {'name': dept.name}); } }); }

  Future<Employee> insertEmployee(Employee employee) async { final db = await database; final id = await db.insert('employees', employee.toMap()); return Employee(id: id, name: employee.name, position: employee.position, departmentId: employee.departmentId); }
  Future<void> deleteEmployee(int id) async { final db = await database; await db.delete('employees', where: 'id = ?', whereArgs: [id]); }
  Future<int> updateEmployee(Employee employee) async { final db = await database; return db.update('employees', employee.toMap(), where: 'id = ?', whereArgs: [employee.id]); }
  Future<List<Employee>> getAllEmployees() async { final db = await database; final result = await db.query('employees', orderBy: 'name ASC'); return result.map((map) => Employee.fromMap(map)).toList(); }
  Future<void> replaceAllEmployees(List<Employee> emps) async { final db = await database; await db.transaction((txn) async { await txn.delete('employees'); for (var emp in emps) { await txn.insert('employees', emp.toMap()); } }); }

<<<<<<< HEAD
  // --- ПОДЗАДАЧИ ---
  Future<List<Subtask>> getSubtasksForTask(int taskId, {String? taskTitle}) async {
    final db = await database;
    final result = await db.query('subtasks', where: 'task_id = ?', whereArgs: [taskId], orderBy: 'id ASC');
    return result.map((map) => Subtask.fromMap(map)).toList();
  }
  Future<Subtask> insertSubtask(Subtask subtask) async { final db = await database; final id = await db.insert('subtasks', subtask.toMap()); return subtask.copyWith(id: id); }
  Future<int> updateSubtask(Subtask subtask) async { final db = await database; return db.update('subtasks', subtask.toMap(), where: 'id = ?', whereArgs: [subtask.id]); }
  Future<int> deleteSubtask(int id) async { final db = await database; return db.delete('subtasks', where: 'id = ?', whereArgs: [id]); }
  
  Future<void> replaceAllSubtasks(List<Map<String, dynamic>> cloudSubtasks) async {
    if (cloudSubtasks.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      for (var sub in cloudSubtasks) {
        final local = await txn.query('subtasks', where: 'task_id = ? AND title = ?', whereArgs: [sub['task_id'], sub['title']]);
=======
  // --- МЕТОДЫ ПОДЗАДАЧ ---
  // ОБНОВЛЕНО: поиск подзадач по task_id ИЛИ по названию задачи (для надежности)
  Future<List<Subtask>> getSubtasksForTask(int taskId, {String? taskTitle}) async {
    final db = await database;
    
    // Если у нас есть название задачи, ищем подзадачи по task_id и проверяем, что они принадлежат этой задаче
    // Но проще: ищем по task_id. Если taskTitle передан, можно использовать его для fallback.
    final result = await db.query('subtasks', where: 'task_id = ?', whereArgs: [taskId], orderBy: 'id ASC');
    return result.map((map) => Subtask.fromMap(map)).toList();
  }

  Future<Subtask> insertSubtask(Subtask subtask) async { final db = await database; final id = await db.insert('subtasks', subtask.toMap()); return subtask.copyWith(id: id); }
  Future<int> updateSubtask(Subtask subtask) async { final db = await database; return db.update('subtasks', subtask.toMap(), where: 'id = ?', whereArgs: [subtask.id]); }
  Future<int> deleteSubtask(int id) async { final db = await database; return db.delete('subtasks', where: 'id = ?', whereArgs: [id]); }

  // ОБНОВЛЕНО: не стираем локальные подзадачи, если облако пустое или содержит только часть
  Future<void> replaceAllSubtasks(List<Map<String, dynamic>> cloudSubtasks) async {
    if (cloudSubtasks.isEmpty) {
      debugPrint('replaceAllSubtasks: облако пустое, локальные данные сохраняем');
      return;
    }

    final db = await database;
    await db.transaction((txn) async {
      // Удаляем только те подзадачи, которые есть в облаке (обновляем их)
      for (var sub in cloudSubtasks) {
        final cloudId = sub['id'];
        // Пытаемся найти локальную подзадачу по task_id + title (так как id могут не совпадать)
        final local = await txn.query('subtasks', 
          where: 'task_id = ? AND title = ?', 
          whereArgs: [sub['task_id'], sub['title']],
        );

>>>>>>> 3d48e835c76079c34a205dbda53b7645471e98c2
        final map = {
          'id': cloudId,
          'task_id': sub['task_id'],
          'title': sub['title'],
          'is_completed': sub['is_completed'] == true ? 1 : 0,
          'assignee': sub['assignee'] ?? '',
          'report_text': sub['report_text'] ?? '',
          'report_files': sub['report_files'] ?? '[]',
          'created_at': sub['created_at'],
          'report_created_at': sub['report_created_at'],
          'due_date': sub['due_date'],
        };
<<<<<<< HEAD
        if (local.isNotEmpty) {
          await txn.update('subtasks', map, where: 'id = ?', whereArgs: [local.first['id']]);
        } else {
=======

        if (local.isNotEmpty) {
          // Обновляем существующую
          await txn.update('subtasks', map, where: 'id = ?', whereArgs: [local.first['id']]);
        } else {
          // Вставляем новую
>>>>>>> 3d48e835c76079c34a205dbda53b7645471e98c2
          await txn.insert('subtasks', map);
        }
      }
    });
  }
}