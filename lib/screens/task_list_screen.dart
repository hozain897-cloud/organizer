import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../database/db_helper.dart';
import '../models/task.dart';
import '../models/employee.dart';
import '../widgets/kanban_board.dart';
import 'task_details_screen.dart';
import '../services/sync_service.dart';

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
  String _currentAssigneeFilter = 'Все';

  StreamSubscription<SyncEvent>? _syncSub;

  @override
  void initState() {
    super.initState();
    _loadCategories();
    _loadEmployees();
    _loadTasks();

    _syncSub = SyncService.instance.dataChanged.listen((event) {
      if (!mounted) return;
      if (event.table == SyncTable.tasks || event.table == SyncTable.categories) {
        _loadCategories();
        _loadTasks();
      } else if (event.table == SyncTable.employees) {
        _loadEmployees();
      }
    });
  }

  @override
  void dispose() {
    _syncSub?.cancel();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    final cats = await _db.getAllCategories();
    if (mounted) setState(() => _categories = cats);
  }

  Future<void> _loadEmployees() async {
    final emps = await _db.getAllEmployees();
    if (mounted) setState(() => _employees = emps);
  }

  Future<void> _loadTasks() async {
    if (mounted) setState(() => _isLoading = true);
    final tasks = await _db.getAllTasks(
      categoryFilter: _currentFilter == 'Все' ? null : _currentFilter,
      assigneeFilter: _currentAssigneeFilter == 'Все' ? null : _currentAssigneeFilter,
      isPlannerTask: false,
    );
    if (mounted) setState(() {
      _tasks = tasks;
      _isLoading = false;
    });
  }

  // ФУНКЦИЯ ДЛЯ ОБРАБОТКИ ОШИБКИ JWT
  Future<void> _handleAuthError(dynamic e) async {
    if (e is PostgrestException && e.code == 'PGRST303') {
      debugPrint('Токен истек. Принудительный выход...');
      await Supabase.instance.client.auth.signOut();
    } else if (e.toString().contains('JWT expired')) {
      debugPrint('Токен истек (строка). Принудительный выход...');
      await Supabase.instance.client.auth.signOut();
    }
  }

  Future<void> _manualSyncTasks() async {
    if (!SyncService.instance.isOnline) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Нет интернета')));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Синхронизация задач...')));
    try {
      await SyncService.instance.pullCategories();
      final cloudTasks = await Supabase.instance.client.from('tasks').select();
      final regularTasks = cloudTasks
          .where((json) => json['is_planner_task'] != true)
          .map((json) => Task(
                id: json['id'],
                title: json['title'],
                isCompleted: json['is_completed'] ?? false,
                dueDate: json['due_date'] != null ? DateTime.parse(json['due_date']) : null,
                category: json['category'] ?? '',
                status: json['status'] ?? 0,
                assignee: json['assignee'] ?? '',
                isPlannerTask: false,
                createdAt: json['created_at'] != null ? DateTime.parse(json['created_at']) : null,
              ))
          .toList();
      await _db.syncTasks(regularTasks, false);
      await _loadCategories();
      await _loadTasks();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Обновлено задач: ${regularTasks.length}')),
        );
      }
    } catch (e) {
      await _handleAuthError(e); // Проверяем на JWT expired
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка: $e')));
      }
    }
  }

  double _calculateProgress(Task task) {
    if (task.isCompleted) return 1.0;
    if (task.createdAt == null || task.dueDate == null) return 0.0;
    final totalSeconds = task.dueDate!.difference(task.createdAt!).inSeconds;
    if (totalSeconds <= 0) return 1.0;
    final elapsedSeconds = DateTime.now().difference(task.createdAt!).inSeconds;
    return (elapsedSeconds / totalSeconds).clamp(0.0, 1.0);
  }

  Widget _buildAssigneeFilterMenu() {
    return PopupMenuButton<String>(
      icon: Icon(
        Icons.person_search,
        color: _currentAssigneeFilter == 'Все' ? null : Colors.indigo,
      ),
      tooltip: 'Фильтр по ответственному',
      onSelected: (value) {
        setState(() => _currentAssigneeFilter = value);
        _loadTasks();
      },
      itemBuilder: (context) => [
        const PopupMenuItem(value: 'Все', child: Text('Все ответственные')),
        ..._employees.map((e) => PopupMenuItem(value: e.name, child: Text(e.name))),
      ],
    );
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
                        if (name.isEmpty) return;
                        if (_categories.contains(name)) return;
                        final success = await _db.insertCategory(name);
                        if (success) {
                          setState(() => _categories.add(name));
                          setStateDialog(() {});
                          catController.clear();
                          if (SyncService.instance.isOnline) {
                            try { await Supabase.instance.client.from('categories').insert({'name': name, 'user_id': Supabase.instance.client.auth.currentUser!.id}); } catch (e) {
                              await _handleAuthError(e);
                            }
                          } else {
                            await _db.addToSyncQueue('categories', 'insert', {'name': name, 'user_id': Supabase.instance.client.auth.currentUser!.id}, '', '');
                          }
                        }
                      },
                    ),
                  ],
                ),
                const Divider(),
                Expanded(
                  child: _categories.isEmpty
                      ? const Center(child: Text('Нет категорий'))
                      : ListView.builder(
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
                                  setState(() => _categories.remove(cat));
                                  setStateDialog(() {});
                                  if (SyncService.instance.isOnline) {
                                    try { await Supabase.instance.client.from('categories').delete().eq('name', cat).eq('user_id', Supabase.instance.client.auth.currentUser!.id); } catch (e) {
                                      await _handleAuthError(e);
                                    }
                                  } else {
                                    await _db.addToSyncQueue('categories', 'delete', {}, 'name', cat);
                                  }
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
    String selectedCategory = (taskToEdit?.category ?? '').trim();
    String selectedAssignee = (taskToEdit?.assignee ?? '').trim();

    final uniqueCategories = _categories.map((c) => c.trim()).where((c) => c.isNotEmpty).toSet().toList();
    final uniqueEmployees = _employees.map((e) => e.name.trim()).where((n) => n.isNotEmpty).toSet().toList();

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
                  initialValue: selectedAssignee,
                  decoration: const InputDecoration(labelText: 'Ответственный', prefixIcon: Icon(Icons.person_outline), border: OutlineInputBorder()),
                  items: [
                    const DropdownMenuItem<String>(value: '', child: Text('Не назначен', style: TextStyle(color: Colors.grey))),
                    if (selectedAssignee.isNotEmpty && !uniqueEmployees.contains(selectedAssignee))
                      DropdownMenuItem<String>(value: selectedAssignee, child: Text(selectedAssignee)),
                    ...uniqueEmployees.map((emp) => DropdownMenuItem<String>(value: emp, child: Text(emp))),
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
                    if (selectedCategory.isNotEmpty && !uniqueCategories.contains(selectedCategory))
                      DropdownMenuItem<String>(value: selectedCategory, child: Text(selectedCategory)),
                    ...uniqueCategories.map((String value) => DropdownMenuItem<String>(value: value, child: Text(value))),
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
                    title: title,
                    dueDate: selectedDate,
                    category: selectedCategory,
                    assignee: selectedAssignee,
                    status: 0,
                    isPlannerTask: false,
                    createdAt: DateTime.now(),
                  );
                  await _db.insertTask(newTask);
                  final data = {
                    'title': newTask.title,
                    'is_completed': newTask.isCompleted,
                    'due_date': newTask.dueDate?.toIso8601String(),
                    'category': newTask.category,
                    'user_id': Supabase.instance.client.auth.currentUser!.id,
                    'status': newTask.status,
                    'assignee': newTask.assignee,
                    'is_planner_task': false,
                    'created_at': newTask.createdAt?.toIso8601String(),
                  };
                  if (SyncService.instance.isOnline) {
                    try { await Supabase.instance.client.from('tasks').insert(data); } catch (e) {
                      await _handleAuthError(e);
                      await _db.addToSyncQueue('tasks', 'insert', data, '', '');
                    }
                  } else {
                    await _db.addToSyncQueue('tasks', 'insert', data, '', '');
                  }
                } else {
                  final updatedTask = taskToEdit.copyWith(title: title, dueDate: selectedDate, category: selectedCategory, assignee: selectedAssignee);
                  await _db.updateTask(updatedTask);
                  final data = {
                    'title': updatedTask.title,
                    'due_date': updatedTask.dueDate?.toIso8601String(),
                    'category': updatedTask.category,
                    'assignee': updatedTask.assignee,
                  };
                  if (SyncService.instance.isOnline) {
                    try { await Supabase.instance.client.from('tasks').update(data).eq('title', taskToEdit.title).eq('user_id', Supabase.instance.client.auth.currentUser!.id); } catch (e) {
                      await _handleAuthError(e);
                      await _db.addToSyncQueue('tasks', 'update', data, 'title', taskToEdit.title);
                    }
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
      try { await Supabase.instance.client.from('tasks').update(data).eq('title', updatedTask.title).eq('user_id', Supabase.instance.client.auth.currentUser!.id); } catch (e) {
        await _handleAuthError(e);
      }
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
      try { await Supabase.instance.client.from('tasks').delete().eq('title', task.title).eq('user_id', Supabase.instance.client.auth.currentUser!.id); } catch (e) {
        await _handleAuthError(e);
      }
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
          _buildAssigneeFilterMenu(),
          IconButton(icon: const Icon(Icons.cloud_sync), tooltip: 'Синхронизировать', onPressed: _manualSyncTasks),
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
                    label: Text(cat),
                    selected: _currentFilter == cat,
                    onSelected: (selected) {
                      if (selected) {
                        setState(() => _currentFilter = cat);
                        _loadTasks();
                      }
                    },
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
                        double progress = _calculateProgress(task);

                        return Dismissible(
                          key: ValueKey(task.id),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(12)),
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 20),
                            child: const Icon(Icons.delete, color: Colors.white),
                          ),
                          onDismissed: (_) => _deleteTask(task),
                          child: Card(
                            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            elevation: 1,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            clipBehavior: Clip.antiAlias,
                            child: Stack(
                              children: [
                                Positioned.fill(
                                  child: task.isCompleted
                                      ? Container(color: Colors.green.shade100.withOpacity(0.5))
                                      : FractionallySizedBox(
                                          alignment: Alignment.centerLeft,
                                          widthFactor: progress,
                                          child: Container(
                                            color: isOverdue ? Colors.red.shade200.withOpacity(0.6) : Colors.red.shade100.withOpacity(0.4),
                                          ),
                                        ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 8.0),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          SizedBox(height: 24, child: Checkbox(value: task.isCompleted, onChanged: (_) => _toggleTask(task), materialTapTargetSize: MaterialTapTargetSize.shrinkWrap)),
                                          Text(task.createdAt != null ? DateFormat('dd.MM.yyyy').format(task.createdAt!) : '--.--.----', style: const TextStyle(fontSize: 9, color: Colors.grey)),
                                        ],
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: InkWell(
                                          onTap: () {
                                            Navigator.push(context, MaterialPageRoute(builder: (context) => TaskDetailsScreen(task: task))).then((_) => _loadTasks());
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.only(top: 2.0),
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(task.title, style: TextStyle(fontSize: 15, decoration: task.isCompleted ? TextDecoration.lineThrough : null, color: task.isCompleted ? Colors.grey : Colors.black87)),
                                                const SizedBox(height: 4),
                                                Row(
                                                  children: [
                                                    if (task.category.isNotEmpty) Text('${task.category}', style: const TextStyle(fontSize: 11, color: Colors.blueGrey)),
                                                    if (task.category.isNotEmpty && task.assignee.isNotEmpty) const Text(' • ', style: TextStyle(fontSize: 11, color: Colors.grey)),
                                                    if (task.assignee.isNotEmpty) Text(task.assignee, style: const TextStyle(fontSize: 11, color: Colors.indigo)),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          SizedBox(height: 24, child: InkWell(onTap: () => _showAddEditDialog(task), child: const Icon(Icons.edit, size: 18, color: Colors.grey))),
                                          Text(
                                            task.dueDate != null ? DateFormat('dd.MM.yyyy').format(task.dueDate!) : '--.--.----',
                                            style: TextStyle(fontSize: 9, color: isOverdue ? Colors.red : Colors.grey, fontWeight: isOverdue ? FontWeight.bold : FontWeight.normal),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
      floatingActionButton: FloatingActionButton(onPressed: () => _showAddEditDialog(), child: const Icon(Icons.add)),
    );
  }
}