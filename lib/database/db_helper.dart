import 'dart:io';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../models/task.dart';
import '../models/note.dart';
import '../models/department.dart';
import '../models/employee.dart';
import '../models/subtask.dart'; // <-- Импортируем подзадачи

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
    return await openDatabase(path, version: 12, onCreate: _createDB, onUpgrade: _upgradeDB);
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''CREATE TABLE tasks (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL, isCompleted INTEGER NOT NULL DEFAULT 0, dueDate TEXT, category TEXT NOT NULL DEFAULT '', status INTEGER NOT NULL DEFAULT 0, assignee TEXT NOT NULL DEFAULT '', isPlannerTask INTEGER NOT NULL DEFAULT 0)''');
    await db.execute('''CREATE TABLE notes (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL, content TEXT NOT NULL, createdAt TEXT NOT NULL)''');
    await db.execute('''CREATE TABLE categories (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE)''');
    await db.execute('''CREATE TABLE departments (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE)''');
    await db.execute('''CREATE TABLE employees (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, position TEXT NOT NULL DEFAULT '', department_id INTEGER)''');
    
    // НОВОЕ: Таблица подзадач
    await db.execute('''CREATE TABLE subtasks (id INTEGER PRIMARY KEY AUTOINCREMENT, task_id INTEGER, title TEXT NOT NULL, is_completed INTEGER NOT NULL DEFAULT 0)''');

    await db.insert('categories', {'name': 'Работа'});
    await db.insert('categories', {'name': 'Дом'});
    await db.insert('categories', {'name': 'Учёба'});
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
    if (oldVersion < 11) {
      await db.execute("ALTER TABLE tasks ADD COLUMN isPlannerTask INTEGER NOT NULL DEFAULT 0");
    }
    if (oldVersion < 12) {
      await db.execute('''CREATE TABLE IF NOT EXISTS subtasks (id INTEGER PRIMARY KEY AUTOINCREMENT, task_id INTEGER, title TEXT NOT NULL, is_completed INTEGER NOT NULL DEFAULT 0)''');
    }
  }

  // --- ЗАДАЧИ ---
  Future<Task> insertTask(Task task) async { final db = await database; final id = await db.insert('tasks', task.toMap()); return task.copyWith(id: id); }
  Future<List<Task>> getAllTasks({String? categoryFilter, bool? isPlannerTask}) async {
    final db = await database;
    List<String> whereParts = [];
    List<dynamic> whereArgs = [];
    if (categoryFilter != null && categoryFilter != 'Все') { whereParts.add('category = ?'); whereArgs.add(categoryFilter); }
    if (isPlannerTask != null) { whereParts.add('isPlannerTask = ?'); whereArgs.add(isPlannerTask ? 1 : 0); }
    String? where = whereParts.isNotEmpty ? whereParts.join(' AND ') : null;
    final result = await db.query('tasks', where: where, whereArgs: whereArgs.isNotEmpty ? whereArgs : null, orderBy: 'isCompleted ASC, dueDate ASC, id DESC');
    return result.map((map) => Task.fromMap(map)).toList();
  }
  Future<int> updateTask(Task task) async { final db = await database; return db.update('tasks', task.toMap(), where: 'id = ?', whereArgs: [task.id]); }
  Future<int> deleteTask(int id) async { final db = await database; return db.delete('tasks', where: 'id = ?', whereArgs: [id]); }

  // --- ПОДЗАДАЧИ (НОВОЕ) ---
  Future<List<Subtask>> getSubtasksForTask(int taskId) async {
    final db = await database;
    final result = await db.query('subtasks', where: 'task_id = ?', whereArgs: [taskId], orderBy: 'id ASC');
    return result.map((map) => Subtask.fromMap(map)).toList();
  }

  Future<Subtask> insertSubtask(Subtask subtask) async {
    final db = await database;
    final id = await db.insert('subtasks', subtask.toMap());
    return subtask.copyWith(id: id);
  }

  Future<int> updateSubtask(Subtask subtask) async {
    final db = await database;
    return db.update('subtasks', subtask.toMap(), where: 'id = ?', whereArgs: [subtask.id]);
  }

  Future<int> deleteSubtask(int id) async {
    final db = await database;
    return db.delete('subtasks', where: 'id = ?', whereArgs: [id]);
  }

  // --- ОСТАЛЬНЫЕ МЕТОДЫ (Заметки, Категории, Команда) ---
  Future<Note> insertNote(Note note) async { final db = await database; final id = await db.insert('notes', note.toMap()); return Note(id: id, title: note.title, content: note.content, createdAt: note.createdAt); }
  Future<List<Note>> getAllNotes() async { final db = await database; final result = await db.query('notes', orderBy: 'createdAt DESC'); return result.map((map) => Note.fromMap(map)).toList(); }
  Future<int> deleteNote(int id) async { final db = await database; return db.delete('notes', where: 'id = ?', whereArgs: [id]); }

  Future<List<String>> getAllCategories() async { final db = await database; final result = await db.query('categories', orderBy: 'id ASC'); return result.map((map) => map['name'] as String).toList(); }
  Future<void> insertCategory(String name) async { final db = await database; try { await db.insert('categories', {'name': name}); } catch (e) {} }
  Future<void> deleteCategory(String name) async { final db = await database; await db.delete('categories', where: 'name = ?', whereArgs: [name]); }

  Future<List<Department>> getAllDepartments() async { final db = await database; final result = await db.query('departments', orderBy: 'id ASC'); return result.map((map) => Department.fromMap(map)).toList(); }
  Future<Department> insertDepartment(String name) async { final db = await database; final id = await db.insert('departments', {'name': name}); return Department(id: id, name: name); }
  Future<void> deleteDepartment(int id) async { final db = await database; await db.delete('departments', where: 'id = ?', whereArgs: [id]); }
  Future<int> updateDepartment(Department department) async { final db = await database; return db.update('departments', {'name': department.name}, where: 'id = ?', whereArgs: [department.id]); }

  Future<List<Employee>> getAllEmployees() async { final db = await database; final result = await db.query('employees', orderBy: 'name ASC'); return result.map((map) => Employee.fromMap(map)).toList(); }
  Future<Employee> insertEmployee(Employee employee) async { final db = await database; final id = await db.insert('employees', employee.toMap()); return Employee(id: id, name: employee.name, position: employee.position, departmentId: employee.departmentId); }
  Future<void> deleteEmployee(int id) async { final db = await database; await db.delete('employees', where: 'id = ?', whereArgs: [id]); }
  Future<int> updateEmployee(Employee employee) async { final db = await database; return db.update('employees', employee.toMap(), where: 'id = ?', whereArgs: [employee.id]); }
}