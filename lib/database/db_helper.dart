import 'dart:io';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../models/task.dart';
import '../models/note.dart';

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

    return await openDatabase(
      path, 
      version: 8, // Версия 8
      onCreate: _createDB,
      onUpgrade: _upgradeDB,
    );
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE tasks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        isCompleted INTEGER NOT NULL DEFAULT 0,
        dueDate TEXT,
        category TEXT NOT NULL DEFAULT '',
        status INTEGER NOT NULL DEFAULT 0
      )
    ''');
    
    await db.execute('''
      CREATE TABLE notes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        content TEXT NOT NULL,
        createdAt TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE
      )
    ''');

    // Оставляем только базовые рабочие категории (без "Разное")
    await db.insert('categories', {'name': 'Работа'});
    await db.insert('categories', {'name': 'Дом'});
    await db.insert('categories', {'name': 'Учёба'});
  }

  Future<void> _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) await db.execute('ALTER TABLE tasks ADD COLUMN dueDate TEXT');
    if (oldVersion < 3) await db.execute("ALTER TABLE tasks ADD COLUMN category TEXT NOT NULL DEFAULT ''");
    if (oldVersion < 4) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS notes (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL,
          content TEXT NOT NULL,
          createdAt TEXT NOT NULL
        )
      ''');
    }
    if (oldVersion < 5) await db.execute('ALTER TABLE tasks ADD COLUMN status INTEGER NOT NULL DEFAULT 0');
    if (oldVersion < 6) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS categories (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL UNIQUE
        )
      ''');
      final result = await db.query('categories');
      if (result.isEmpty) {
        await db.insert('categories', {'name': 'Работа'});
        await db.insert('categories', {'name': 'Дом'});
        await db.insert('categories', {'name': 'Учёба'});
      }
    }
    if (oldVersion < 7) {
      await db.update('categories', {'name': 'Разное'}, where: 'name = ?', whereArgs: ['Общее']);
      await db.update('tasks', {'category': 'Разное'}, where: 'category = ?', whereArgs: ['Общее']);
    }
    if (oldVersion < 8) {
      // Очищаем категорию у старых задач и удаляем "Разное" из списка
      await db.update('tasks', {'category': ''}, where: 'category IN (?, ?)', whereArgs: ['Разное', 'Общее']);
      await db.delete('categories', where: 'name IN (?, ?)', whereArgs: ['Разное', 'Общее']);
    }
  }

  // --- МЕТОДЫ ДЛЯ ЗАДАЧ ---
  Future<Task> insertTask(Task task) async {
    final db = await database;
    final id = await db.insert('tasks', task.toMap());
    return task.copyWith(id: id);
  }

  Future<List<Task>> getAllTasks({String? categoryFilter}) async {
    final db = await database;
    String? where;
    List<dynamic>? whereArgs;
    
    if (categoryFilter != null && categoryFilter != 'Все') {
      where = 'category = ?';
      whereArgs = [categoryFilter];
    }

    final result = await db.query(
      'tasks',
      where: where,
      whereArgs: whereArgs,
      orderBy: 'isCompleted ASC, dueDate ASC, id DESC',
    );
    return result.map((map) => Task.fromMap(map)).toList();
  }

  Future<int> updateTask(Task task) async {
    final db = await database;
    return db.update('tasks', task.toMap(), where: 'id = ?', whereArgs: [task.id]);
  }

  Future<int> deleteTask(int id) async {
    final db = await database;
    return db.delete('tasks', where: 'id = ?', whereArgs: [id]);
  }

  // --- МЕТОДЫ ДЛЯ ЗАМЕТОК ---
  Future<Note> insertNote(Note note) async {
    final db = await database;
    final id = await db.insert('notes', note.toMap());
    return Note(id: id, title: note.title, content: note.content, createdAt: note.createdAt);
  }

  Future<List<Note>> getAllNotes() async {
    final db = await database;
    final result = await db.query('notes', orderBy: 'createdAt DESC');
    return result.map((map) => Note.fromMap(map)).toList();
  }

  Future<int> deleteNote(int id) async {
    final db = await database;
    return db.delete('notes', where: 'id = ?', whereArgs: [id]);
  }

  // --- МЕТОДЫ ДЛЯ КАТЕГОРИЙ ---
  Future<List<String>> getAllCategories() async {
    final db = await database;
    final result = await db.query('categories', orderBy: 'id ASC');
    return result.map((map) => map['name'] as String).toList();
  }

  Future<void> insertCategory(String name) async {
    final db = await database;
    try {
      await db.insert('categories', {'name': name});
    } catch (e) {}
  }

  Future<void> deleteCategory(String name) async {
    final db = await database;
    await db.delete('categories', where: 'name = ?', whereArgs: [name]);
  }
}