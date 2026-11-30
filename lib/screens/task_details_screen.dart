import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../database/db_helper.dart';
import '../models/task.dart';
import '../models/subtask.dart';

class TaskDetailsScreen extends StatefulWidget {
  final Task task;

  const TaskDetailsScreen({super.key, required this.task});

  @override
  State<TaskDetailsScreen> createState() => _TaskDetailsScreenState();
}

class _TaskDetailsScreenState extends State<TaskDetailsScreen> {
  final DbHelper _db = DbHelper.instance;
  List<Subtask> _subtasks = [];
  bool _isLoading = true;
  final TextEditingController _subtaskController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadSubtasks();
  }

  Future<void> _loadSubtasks() async {
    setState(() => _isLoading = true);
    final subs = await _db.getSubtasksForTask(widget.task.id!);
    setState(() {
      _subtasks = subs;
      _isLoading = false;
    });
  }

  Future<void> _addSubtask() async {
    final title = _subtaskController.text.trim();
    if (title.isEmpty) return;

    final newSub = Subtask(taskId: widget.task.id, title: title);
    await _db.insertSubtask(newSub);
    
    // Синхронизация с облаком
    try {
      await Supabase.instance.client.from('subtasks').insert({
        'task_id': widget.task.id,
        'title': title,
        'is_completed': false,
        'user_id': Supabase.instance.client.auth.currentUser!.id,
      });
    } catch (e) {
      debugPrint('Ошибка синхронизации подзадачи: $e');
    }

    _subtaskController.clear();
    _loadSubtasks();
  }

  Future<void> _toggleSubtask(Subtask subtask) async {
    final updated = subtask.copyWith(isCompleted: !subtask.isCompleted);
    await _db.updateSubtask(updated);
    
    try {
      await Supabase.instance.client.from('subtasks').update({
        'is_completed': updated.isCompleted,
      }).eq('id', subtask.id!);
    } catch (e) {}

    _loadSubtasks();
  }

  Future<void> _deleteSubtask(Subtask subtask) async {
    await _db.deleteSubtask(subtask.id!);
    try {
      await Supabase.instance.client.from('subtasks').delete().eq('id', subtask.id!);
    } catch (e) {}
    _loadSubtasks();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.task.title),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
      ),
      body: Column(
        children: [
          // Блок с информацией о задаче
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            color: Colors.grey.shade100,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.task.category.isNotEmpty) Text('Категория: ${widget.task.category}'),
                if (widget.task.assignee.isNotEmpty) Text('Ответственный: ${widget.task.assignee}'),
                if (widget.task.dueDate != null) Text('Дедлайн: ${widget.task.dueDate.toString().split(' ')[0]}'),
                
                const SizedBox(height: 16),
                // Кнопка "Отчет" (пока просто заглушка)
                ElevatedButton.icon(
                  icon: const Icon(Icons.upload_file),
                  label: const Text('Добавить отчёт (в разработке)'),
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Функция отчётов с файлами появится в следующем обновлении!')),
                    );
                  },
                ),
              ],
            ),
          ),

          const Padding(
            padding: EdgeInsets.all(16.0),
            child: Text('Подзадачи (Чек-лист)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ),

          // Ввод новой подзадачи
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _subtaskController,
                    decoration: const InputDecoration(hintText: 'Что нужно сделать?', isDense: true),
                    onSubmitted: (_) => _addSubtask(),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.add_circle, color: Colors.indigo, size: 30),
                  onPressed: _addSubtask,
                ),
              ],
            ),
          ),
          const Divider(),

          // Список подзадач
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _subtasks.isEmpty
                    ? const Center(child: Text('Нет подзадач. Добавьте первую!', style: TextStyle(color: Colors.grey)))
                    : ListView.builder(
                        itemCount: _subtasks.length,
                        itemBuilder: (context, index) {
                          final sub = _subtasks[index];
                          return ListTile(
                            leading: Checkbox(
                              value: sub.isCompleted,
                              onChanged: (_) => _toggleSubtask(sub),
                            ),
                            title: Text(
                              sub.title,
                              style: TextStyle(
                                decoration: sub.isCompleted ? TextDecoration.lineThrough : null,
                                color: sub.isCompleted ? Colors.grey : null,
                              ),
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete, color: Colors.red),
                              onPressed: () => _deleteSubtask(sub),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}