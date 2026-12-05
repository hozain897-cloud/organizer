import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../database/db_helper.dart';
import '../models/task.dart';
import '../services/sync_service.dart';

class DayTasksScreen extends StatefulWidget {
  final DateTime day;

  const DayTasksScreen({super.key, required this.day});

  @override
  State<DayTasksScreen> createState() => _DayTasksScreenState();
}

class _DayTasksScreenState extends State<DayTasksScreen> {
  final DbHelper _db = DbHelper.instance;
  List<Task> _tasks = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadTasks();
  }

  Future<void> _loadTasks() async {
    setState(() => _isLoading = true);
    final allTasks = await _db.getAllTasks(isPlannerTask: true);
    setState(() {
      _tasks = allTasks.where((task) {
        if (task.dueDate == null) return false;
        return task.dueDate!.year == widget.day.year &&
               task.dueDate!.month == widget.day.month &&
               task.dueDate!.day == widget.day.day;
      }).toList();
      _isLoading = false;
    });
  }

  Future<void> _toggleTask(Task task) async {
    final updated = task.copyWith(
      isCompleted: !task.isCompleted,
      status: !task.isCompleted ? 2 : 0,
    );
    await _db.updateTask(updated);

    final data = {'is_completed': updated.isCompleted, 'status': updated.status};

    if (SyncService.instance.isOnline) {
      try {
        await Supabase.instance.client.from('tasks').update(data).eq('title', task.title).eq('user_id', Supabase.instance.client.auth.currentUser!.id);
      } catch (e) {}
    } else {
      await _db.addToSyncQueue('tasks', 'update', data, 'title', task.title);
    }
    
    _loadTasks();
  }

  void _showAddTaskDialog() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Задача на ${DateFormat('dd.MM.yyyy').format(widget.day)}'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Что нужно сделать?'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
          ElevatedButton(
            onPressed: () async {
              final title = controller.text.trim();
              if (title.isEmpty) return;
              Navigator.pop(context);

              final newTask = Task(
                title: title, dueDate: widget.day, status: 0, isPlannerTask: true,
                createdAt: DateTime.now(),
              );
              await _db.insertTask(newTask);
              
              final data = {
                'title': newTask.title, 'is_completed': newTask.isCompleted, 
                'due_date': newTask.dueDate?.toIso8601String(), 'category': '',
                'user_id': Supabase.instance.client.auth.currentUser!.id, 
                'status': newTask.status, 'assignee': '', 'is_planner_task': true,
                'created_at': newTask.createdAt?.toIso8601String(),
              };

              if (SyncService.instance.isOnline) {
                try { await Supabase.instance.client.from('tasks').insert(data); } catch (e) { debugPrint('$e'); }
              } else {
                await _db.addToSyncQueue('tasks', 'insert', data, '', '');
              }
              
              _loadTasks();
            },
            child: const Text('Добавить'),
          ),
        ],
      ),
    );
  }

  // НОВОЕ: Окно редактирования (для переноса на другой день)
  void _showEditTaskDialog(Task task) {
    final titleController = TextEditingController(text: task.title);
    DateTime selectedDate = task.dueDate ?? widget.day;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setStateDialog) => AlertDialog(
          title: const Text('Перенести задачу'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                decoration: const InputDecoration(labelText: 'Название'),
              ),
              const SizedBox(height: 16),
              TextButton.icon(
                icon: const Icon(Icons.calendar_today),
                label: Text('Дата: ${DateFormat('dd.MM.yyyy').format(selectedDate)}'),
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: selectedDate,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2030),
                  );
                  if (picked != null) {
                    setStateDialog(() => selectedDate = picked);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
            ElevatedButton(
              onPressed: () async {
                final title = titleController.text.trim();
                if (title.isEmpty) return;
                Navigator.pop(context);

                final updatedTask = task.copyWith(title: title, dueDate: selectedDate);
                await _db.updateTask(updatedTask);

                final data = {
                  'title': updatedTask.title,
                  'due_date': updatedTask.dueDate?.toIso8601String(),
                };

                if (SyncService.instance.isOnline) {
                  try {
                    await Supabase.instance.client.from('tasks').update(data).eq('title', task.title).eq('user_id', Supabase.instance.client.auth.currentUser!.id);
                  } catch (e) { debugPrint('$e'); }
                } else {
                  await _db.addToSyncQueue('tasks', 'update', data, 'title', task.title);
                }

                _loadTasks(); // Перезагружаем, чтобы перенесенная задача исчезла с этого дня
              },
              child: const Text('Сохранить'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(DateFormat('d MMMM yyyy', 'ru_RU').format(widget.day)),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _tasks.isEmpty
              ? const Center(child: Text('На этот день задач нет', style: TextStyle(color: Colors.grey, fontSize: 16)))
              : ListView.builder(
                  padding: const EdgeInsets.all(8),
                  itemCount: _tasks.length,
                  itemBuilder: (context, index) {
                    final task = _tasks[index];
                    return Card(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      child: ListTile(
                        leading: Checkbox(
                          value: task.isCompleted,
                          onChanged: (_) => _toggleTask(task),
                        ),
                        title: Text(
                          task.title,
                          style: TextStyle(
                            decoration: task.isCompleted ? TextDecoration.lineThrough : null,
                            color: task.isCompleted ? Colors.grey : null,
                            fontSize: 16,
                          ),
                        ),
                        subtitle: task.createdAt != null 
                            ? Text('Создано: ${DateFormat('dd.MM.yyyy HH:mm').format(task.createdAt!)}', style: const TextStyle(fontSize: 12, color: Colors.grey))
                            : null,
                        // Добавили кнопку переноса/редактирования
                        trailing: IconButton(
                          icon: const Icon(Icons.edit, color: Colors.blueGrey),
                          onPressed: () => _showEditTaskDialog(task),
                        ),
                        onTap: () => _showEditTaskDialog(task),
                      ),
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddTaskDialog,
        child: const Icon(Icons.add),
      ),
    );
  }
}