import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../database/db_helper.dart';
import '../models/task.dart';
import '../models/employee.dart';
import '../widgets/kanban_board.dart';
import 'task_details_screen.dart';
import '../services/sync_service.dart'; // <-- Импорт синхронизации

class TaskListScreen extends StatefulWidget {
  const TaskListScreen({super.key});

  @override
  State<TaskListScreen> createState() => _TaskListScreenState();
}

class _TaskListScreenState extends State<TaskListScreen> {
  final DbHelper _db = DbHelper.instance;
  List<Task> _tasks = [];
  List<Employee> _employees = [];
  bool _isLoading = true;
  bool _isKanbanView = false;
  List<String> _categories = [];
  String _currentFilter = 'Все';

  StreamSubscription<List<Map<String, dynamic>>>? _tasksSubscription;

  @override
  void initState() {
    super.initState();
    _loadCategories();
    _loadEmployees();
    _loadTasks();
    _subscribeToRealtime();
  }

  @override
  void dispose() {
    _tasksSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    final cats = await _db.getAllCategories();
    setState(() => _categories = cats);
  }

  Future<void> _loadEmployees() async {
    final emps = await _db.getAllEmployees();
    setState(() => _employees = emps);
  }

  Future<void> _loadTasks() async {
    setState(() => _isLoading = true);
    final tasks = await _db.getAllTasks(
      categoryFilter: _currentFilter == 'Все' ? null : _currentFilter,
      isPlannerTask: false,
    );
    setState(() {
      _tasks = tasks;
      _isLoading = false;
    });
  }

  void _subscribeToRealtime() {
    _tasksSubscription?.cancel();
    _tasksSubscription = Supabase.instance.client
        .from('tasks')
        .stream(primaryKey: ['id'])
        .eq('is_planner_task', false)
        .listen((data) async {
          if (!SyncService.instance.isOnline) return; // Если офлайн, не трогаем базу

          final updatedTasks = data.map((json) => Task(
            id: json['id'],
            title: json['title'],
            isCompleted: json['is_completed'] ?? false,
            dueDate: json['due_date'] != null ? DateTime.parse(json['due_date']) : null,
            category: json['category'] ?? '',
            status: json['status'] ?? 0,
            assignee: json['assignee'] ?? '',
            isPlannerTask: false,
            createdAt: json['created_at'] != null ? DateTime.parse(json['created_at']) : null,
          )).toList();

          await _db.syncTasks(updatedTasks, false);
          _loadTasks();
        });
  }

  void _showManageCategoriesDialog() {
    final catController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setStateDialog) => AlertDialog(
          title: const Text('Мои категории'),
          content: SizedBox(
            width: 300,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(child: TextField(controller: catController, decoration: const InputDecoration(hintText: 'Новая категория', isDense: true))),
                    IconButton(
                      icon: const Icon(Icons.add_circle, color: Colors.indigo),
                      onPressed: () async {
                        final name = catController.text.trim();
                        if (name.isNotEmpty) {
                          await _db.insertCategory(name);
                          if (SyncService.instance.isOnline) {
                            try { await Supabase.instance.client.from('categories').insert({'name': name, 'user_id': Supabase.instance.client.auth.currentUser!.id}); } catch (e) {}
                          } else {
                            await _db.addToSyncQueue('categories', 'insert', {'name': name, 'user_id': Supabase.instance.client.auth.currentUser!.id}, '', '');
                          }
                          catController.clear();
                          _loadCategories();
                          setStateDialog(() {});
                        }
                      },
                    ),
                  ],
                ),
                const Divider(),
                Expanded(
                  child: _categories.isEmpty ? const Center(child: Text('Нет категорий')) : ListView.builder(
                    shrinkWrap: true,
                    itemCount: _categories.length,
                    itemBuilder: (context, index) {
                      final cat = _categories[index];
                      return ListTile(
                        title: Text(cat),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete, color: Colors.red),
                          onPressed: () async {
                            await _db.deleteCategory(cat);
                            if (SyncService.instance.isOnline) {
                              try { await Supabase.instance.client.from('categories').delete().eq('name', cat).eq('user_id', Supabase.instance.client.auth.currentUser!.id); } catch (e) {}
                            } else {
                              await _db.addToSyncQueue('categories', 'delete', {}, 'name', cat);
                            }
                            _loadCategories();
                            setStateDialog(() {});
                          },
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Закрыть'))],
        ),
      ),
    );
  }

  void _showAddEditDialog([Task? taskToEdit]) {
    final titleController = TextEditingController(text: taskToEdit?.title ?? '');
    DateTime? selectedDate = taskToEdit?.dueDate;
    String selectedCategory = taskToEdit?.category ?? '';
    String selectedAssignee = taskToEdit?.assignee ?? '';

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setStateDialog) => AlertDialog(
          title: Text(taskToEdit == null ? 'Новая задача' : 'Редактировать задачу'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: titleController, autofocus: true, decoration: const InputDecoration(hintText: 'Что нужно сделать?')),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: selectedAssignee.isNotEmpty && !_employees.any((e) => e.name == selectedAssignee) ? null : (selectedAssignee.isEmpty ? '' : selectedAssignee),
                  decoration: const InputDecoration(labelText: 'Ответственный', prefixIcon: Icon(Icons.person_outline), border: OutlineInputBorder()),
                  items: [
                    const DropdownMenuItem<String>(value: '', child: Text('Не назначен', style: TextStyle(color: Colors.grey))),
                    if (selectedAssignee.isNotEmpty && !_employees.any((e) => e.name == selectedAssignee))
                      DropdownMenuItem<String>(value: selectedAssignee, child: Text(selectedAssignee)),
                    ..._employees.map((emp) => DropdownMenuItem<String>(value: emp.name, child: Text('${emp.name} (${emp.position})'))),
                  ],
                  onChanged: (newValue) { if (newValue != null) setStateDialog(() => selectedAssignee = newValue); },
                ),
                const SizedBox(height: 16),
                TextButton.icon(
                  icon: const Icon(Icons.calendar_today),
                  label: Text(selectedDate == null ? 'Выбрать дедлайн' : 'Дедлайн: ${DateFormat('dd.MM.yyyy').format(selectedDate!)}'),
                  onPressed: () async {
                    final picked = await showDatePicker(context: context, initialDate: DateTime.now(), firstDate: DateTime.now(), lastDate: DateTime(2030));
                    if (picked != null) setStateDialog(() => selectedDate = picked);
                  },
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: selectedCategory,
                  decoration: const InputDecoration(labelText: 'Категория', border: OutlineInputBorder()),
                  items: [
                    const DropdownMenuItem<String>(value: '', child: Text('Без категории', style: TextStyle(color: Colors.grey))),
                    ..._categories.map((String value) => DropdownMenuItem<String>(value: value, child: Text(value))),
                  ],
                  onChanged: (newValue) { if (newValue != null) setStateDialog(() => selectedCategory = newValue); },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
            ElevatedButton(
              onPressed: () async {
                final title = titleController.text.trim();
                if (title.isEmpty) return;
                Navigator.pop(context);

                if (taskToEdit == null) {
                  final newTask = Task(
                    title: title, dueDate: selectedDate, category: selectedCategory, 
                    assignee: selectedAssignee, status: 0, isPlannerTask: false,
                    createdAt: DateTime.now(),
                  );
                  await _db.insertTask(newTask);
                  
                  final data = {
                    'title': newTask.title, 'is_completed': newTask.isCompleted, 'due_date': newTask.dueDate?.toIso8601String(),
                    'category': newTask.category, 'user_id': Supabase.instance.client.auth.currentUser!.id,
                    'status': newTask.status, 'assignee': newTask.assignee, 'is_planner_task': false,
                    'created_at': newTask.createdAt?.toIso8601String(),
                  };

                  if (SyncService.instance.isOnline) {
                    try { await Supabase.instance.client.from('tasks').insert(data); } catch (e) { debugPrint('$e'); }
                  } else {
                    await _db.addToSyncQueue('tasks', 'insert', data, '', '');
                  }
                } else {
                  final updatedTask = taskToEdit.copyWith(title: title, dueDate: selectedDate, category: selectedCategory, assignee: selectedAssignee);
                  await _db.updateTask(updatedTask);

                  final data = {
                    'title': updatedTask.title, 'due_date': updatedTask.dueDate?.toIso8601String(),
                    'category': updatedTask.category, 'assignee': updatedTask.assignee,
                  };

                  if (SyncService.instance.isOnline) {
                    try {
                      await Supabase.instance.client.from('tasks').update(data).eq('title', taskToEdit.title).eq('user_id', Supabase.instance.client.auth.currentUser!.id);
                    } catch (e) { debugPrint('$e'); }
                  } else {
                    await _db.addToSyncQueue('tasks', 'update', data, 'title', taskToEdit.title);
                  }
                }
                _loadTasks();
              },
              child: Text(taskToEdit == null ? 'Добавить' : 'Сохранить'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _updateTaskStatus(Task updatedTask) async {
    await _db.updateTask(updatedTask);

    final data = {'is_completed': updatedTask.isCompleted, 'status': updatedTask.status};

    if (SyncService.instance.isOnline) {
      try {
        await Supabase.instance.client.from('tasks').update(data).eq('title', updatedTask.title).eq('user_id', Supabase.instance.client.auth.currentUser!.id);
      } catch (e) {}
    } else {
      await _db.addToSyncQueue('tasks', 'update', data, 'title', updatedTask.title);
    }
    _loadTasks();
  }

  Future<void> _toggleTask(Task task) async {
    await _updateTaskStatus(task.copyWith(isCompleted: !task.isCompleted, status: !task.isCompleted ? 2 : 0));
  }

  Future<void> _deleteTask(Task task) async {
    if (task.id == null) return;
    await _db.deleteTask(task.id!);

    if (SyncService.instance.isOnline) {
      try { await Supabase.instance.client.from('tasks').delete().eq('title', task.title).eq('user_id', Supabase.instance.client.auth.currentUser!.id); } catch (e) {}
    } else {
      await _db.addToSyncQueue('tasks', 'delete', {}, 'title', task.title);
    }
    
    setState(() => _tasks.removeWhere((t) => t.id == task.id));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Мои задачи'),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          IconButton(icon: const Icon(Icons.category), onPressed: _showManageCategoriesDialog),
          IconButton(icon: Icon(_isKanbanView ? Icons.view_list : Icons.view_kanban), onPressed: () => setState(() => _isKanbanView = !_isKanbanView)),
          IconButton(icon: const Icon(Icons.logout), onPressed: () async => await Supabase.instance.client.auth.signOut()),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(50),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              children: ['Все', ..._categories].map((cat) {
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(cat), selected: _currentFilter == cat,
                    onSelected: (selected) { if (selected) { setState(() => _currentFilter = cat); _loadTasks(); } },
                  ),
                );
              }).toList(),
            ),
          ),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _isKanbanView
              ? KanbanBoard(tasks: _tasks, onStatusChange: _updateTaskStatus)
              : _tasks.isEmpty
                  ? const Center(child: Text('Пока пусто.\nНажмите + чтобы добавить задачу.', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: Colors.grey)))
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: _tasks.length,
                      itemBuilder: (context, index) {
                        final task = _tasks[index];
                        bool isOverdue = task.dueDate != null && task.dueDate!.isBefore(DateTime.now()) && !task.isCompleted;

                        return Dismissible(
                          key: ValueKey(task.id),
                          direction: DismissDirection.endToStart,
                          background: Container(margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(12)), alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 20), child: const Icon(Icons.delete, color: Colors.white)),
                          onDismissed: (_) => _deleteTask(task),
                          child: Card(
                            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            elevation: 1,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            child: ListTile(
                              leading: Checkbox(value: task.isCompleted, onChanged: (_) => _toggleTask(task)),
                              onTap: () {
                                Navigator.push(context, MaterialPageRoute(builder: (context) => TaskDetailsScreen(task: task))).then((_) => _loadTasks());
                              },
                              title: Text(task.title, style: TextStyle(decoration: task.isCompleted ? TextDecoration.lineThrough : null, color: task.isCompleted ? Colors.grey : null)),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (task.category.isNotEmpty) Text('Категория: ${task.category}', style: const TextStyle(fontSize: 12, color: Colors.blueGrey)),
                                  if (task.assignee.isNotEmpty) Text('Ответственный: ${task.assignee}', style: const TextStyle(fontSize: 12, color: Colors.indigo)),
                                  if (task.dueDate != null) Text('Дедлайн: ${DateFormat('dd.MM.yyyy').format(task.dueDate!)}', style: TextStyle(fontSize: 12, color: isOverdue ? Colors.red.shade900 : Colors.grey, fontWeight: isOverdue ? FontWeight.bold : FontWeight.normal)),
                                  if (task.createdAt != null) Text('Создано: ${DateFormat('dd.MM.yyyy HH:mm').format(task.createdAt!)}', style: const TextStyle(fontSize: 10, color: Colors.grey)),
                                ],
                              ),
                              trailing: IconButton(icon: const Icon(Icons.edit, size: 20, color: Colors.grey), onPressed: () => _showAddEditDialog(task)),
                            ),
                          ),
                        );
                      },
                    ),
      floatingActionButton: FloatingActionButton(onPressed: () => _showAddEditDialog(), child: const Icon(Icons.add)),
    );
  }
}