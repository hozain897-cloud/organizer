import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../database/db_helper.dart';
import '../models/task.dart';
import '../widgets/kanban_board.dart';

class TaskListScreen extends StatefulWidget {
  const TaskListScreen({super.key});

  @override
  State<TaskListScreen> createState() => _TaskListScreenState();
}

class _TaskListScreenState extends State<TaskListScreen> {
  final DbHelper _db = DbHelper.instance;
  List<Task> _tasks = [];
  bool _isLoading = true;
  bool _isKanbanView = false;

  final List<String> _categories = ['Работа', 'Дом', 'Учёба', 'Общее'];
  String _currentFilter = 'Все';

  @override
  void initState() {
    super.initState();
    _loadTasks();
  }

  Future<void> _loadTasks() async {
    setState(() => _isLoading = true);
    final tasks = await _db.getAllTasks(
      categoryFilter: _currentFilter == 'Все' ? null : _currentFilter,
    );
    setState(() {
      _tasks = tasks;
      _isLoading = false;
    });
  }

  Future<void> _addTask(String title, DateTime? dueDate, String category) async {
    if (title.trim().isEmpty) return;
    final newTask = Task(
      title: title.trim(),
      dueDate: dueDate,
      category: category,
      status: 0,
    );

    await _db.insertTask(newTask);

    try {
      await Supabase.instance.client.from('tasks').insert({
        'title': newTask.title,
        'is_completed': newTask.isCompleted,
        'due_date': newTask.dueDate?.toIso8601String(),
        'category': newTask.category,
        'user_id': Supabase.instance.client.auth.currentUser!.id,
        'status': newTask.status,
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка синхронизации: $e')),
        );
      }
    }
    _loadTasks();
  }

  Future<void> _updateTaskStatus(Task updatedTask) async {
    await _db.updateTask(updatedTask);
    
    try {
      await Supabase.instance.client
          .from('tasks')
          .update({
            'is_completed': updatedTask.isCompleted,
            'status': updatedTask.status,
          })
          .eq('title', updatedTask.title)
          // ДОБАВЛЯЕМ ПРОВЕРКУ: обновляем только СВОИ задачи!
          .eq('user_id', Supabase.instance.client.auth.currentUser!.id);
    } catch (e) {
      debugPrint('Ошибка синхронизации статуса: $e');
    }
    
    _loadTasks();
  }

  Future<void> _toggleTask(Task task) async {
    final updated = task.copyWith(
      isCompleted: !task.isCompleted,
      status: !task.isCompleted ? 2 : 0,
    );
    await _updateTaskStatus(updated);
  }

  Future<void> _deleteTask(Task task) async {
    if (task.id == null) return;
    await _db.deleteTask(task.id!);
    
    try {
      await Supabase.instance.client
          .from('tasks')
          .delete()
          .eq('title', task.title)
          // ДОБАВЛЯЕМ ПРОВЕРКУ: удаляем только СВОИ задачи!
          .eq('user_id', Supabase.instance.client.auth.currentUser!.id);
    } catch (e) {
      debugPrint('Ошибка удаления из облака: $e');
    }
    
    setState(() => _tasks.removeWhere((t) => t.id == task.id));
  }

  void _showAddDialog() {
    final controller = TextEditingController();
    DateTime? selectedDate;
    String selectedCategory = _categories.first;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              title: const Text('Новая задача'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: controller,
                    autofocus: true,
                    decoration: const InputDecoration(hintText: 'Что нужно сделать?'),
                  ),
                  const SizedBox(height: 16),
                  TextButton.icon(
                    icon: const Icon(Icons.calendar_today),
                    label: Text(
                      selectedDate == null
                          ? 'Выбрать дедлайн'
                          : 'Дедлайн: ${DateFormat('dd.MM.yyyy').format(selectedDate!)}',
                    ),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: DateTime.now(),
                        firstDate: DateTime.now(),
                        lastDate: DateTime(2030),
                      );
                      if (picked != null) {
                        setStateDialog(() => selectedDate = picked);
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: selectedCategory,
                    decoration: const InputDecoration(
                      labelText: 'Категория',
                      border: OutlineInputBorder(),
                    ),
                    items: _categories.map((String value) {
                      return DropdownMenuItem<String>(
                        value: value,
                        child: Text(value),
                      );
                    }).toList(),
                    onChanged: (newValue) {
                      if (newValue != null) {
                        setStateDialog(() => selectedCategory = newValue);
                      }
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Отмена'),
                ),
                ElevatedButton(
                  onPressed: () {
                    _addTask(controller.text, selectedDate, selectedCategory);
                    Navigator.pop(context);
                  },
                  child: const Text('Добавить'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Мои задачи'),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          IconButton(
            icon: Icon(_isKanbanView ? Icons.view_list : Icons.view_kanban),
            tooltip: _isKanbanView ? 'Показать списком' : 'Показать канбаном',
            onPressed: () {
              setState(() {
                _isKanbanView = !_isKanbanView;
              });
            },
          ),
          IconButton(
            icon: const Icon(Icons.cloud_sync),
            tooltip: 'Синхронизировать',
            onPressed: () async {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Скачиваем данные...')),
              );
              try {
                final cloudData = await Supabase.instance.client.from('tasks').select();
                int addedCount = 0;
                for (var row in cloudData) {
                  final localTasks = await _db.getAllTasks();
                  bool exists = localTasks.any((t) => t.title == row['title']);
                  if (!exists) {
                    await _db.insertTask(Task(
                      title: row['title'],
                      isCompleted: row['is_completed'] ?? false,
                      dueDate: row['due_date'] != null ? DateTime.parse(row['due_date']) : null,
                      category: row['category'] ?? 'Общее',
                      status: row['status'] ?? 0,
                    ));
                    addedCount++;
                  }
                }
                _loadTasks();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Синхронизация завершена! Добавлено: $addedCount')),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Ошибка: $e')),
                  );
                }
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Выйти',
            onPressed: () async {
              await Supabase.instance.client.auth.signOut();
            },
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(50),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              children: ['Все', ..._categories].map((cat) {
                final isSelected = _currentFilter == cat;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(cat),
                    selected: isSelected,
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
              ? KanbanBoard(
                  tasks: _tasks,
                  onStatusChange: _updateTaskStatus,
                )
              : _tasks.isEmpty
                  ? const Center(
                      child: Text(
                        'Пока пусто.\nНажмите + чтобы добавить задачу.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 16, color: Colors.grey),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: _tasks.length,
                      itemBuilder: (context, index) {
                        final task = _tasks[index];
                        bool isOverdue = task.dueDate != null &&
                            task.dueDate!.isBefore(DateTime.now()) &&
                            !task.isCompleted;

                        return Dismissible(
                          key: ValueKey(task.id),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.red,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 20),
                            child: const Icon(Icons.delete, color: Colors.white),
                          ),
                          onDismissed: (_) => _deleteTask(task),
                          child: Card(
                            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            elevation: 1,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            child: CheckboxListTile(
                              tileColor: isOverdue ? Colors.red.shade100.withOpacity(0.5) : null,
                              activeColor: isOverdue ? Colors.red : null,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              title: Text(
                                task.title,
                                style: TextStyle(
                                  decoration: task.isCompleted
                                      ? TextDecoration.lineThrough
                                      : null,
                                  color: task.isCompleted ? Colors.grey : null,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Категория: ${task.category}',
                                    style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
                                  ),
                                  if (task.dueDate != null)
                                    Text(
                                      'Дедлайн: ${DateFormat('dd.MM.yyyy').format(task.dueDate!)}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: isOverdue ? Colors.red.shade900 : Colors.grey,
                                        fontWeight: isOverdue ? FontWeight.bold : FontWeight.normal,
                                      ),
                                    ),
                                ],
                              ),
                              value: task.isCompleted,
                              onChanged: (_) => _toggleTask(task),
                            ),
                          ),
                        );
                      },
                    ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddDialog,
        child: const Icon(Icons.add),
      ),
    );
  }
}