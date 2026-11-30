import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../database/db_helper.dart';
import '../models/task.dart';
import '../models/employee.dart'; // <-- Импортируем модель сотрудника
import '../widgets/kanban_board.dart';

class TaskListScreen extends StatefulWidget {
  const TaskListScreen({super.key});

  @override
  State<TaskListScreen> createState() => _TaskListScreenState();
}

class _TaskListScreenState extends State<TaskListScreen> {
  final DbHelper _db = DbHelper.instance;
  List<Task> _tasks = [];
  List<Employee> _employees = []; // <-- Список сотрудников для выбора
  bool _isLoading = true;
  bool _isKanbanView = false;

  List<String> _categories = [];
  String _currentFilter = 'Все';

  @override
  void initState() {
    super.initState();
    _loadCategories();
    _loadEmployees(); // Загружаем сотрудников при старте
    _loadTasks();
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
    final tasks = await _db.getAllTasks(categoryFilter: _currentFilter == 'Все' ? null : _currentFilter);
    setState(() { _tasks = tasks; _isLoading = false; });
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
                          try { await Supabase.instance.client.from('categories').insert({'name': name, 'user_id': Supabase.instance.client.auth.currentUser!.id}); } catch (e) {}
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
                            try { await Supabase.instance.client.from('categories').delete().eq('name', cat).eq('user_id', Supabase.instance.client.auth.currentUser!.id); } catch (e) {}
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

  // УНИВЕРСАЛЬНЫЙ ДИАЛОГ (ДОБАВЛЕНИЕ И РЕДАКТИРОВАНИЕ)
  void _showAddEditDialog([Task? taskToEdit]) {
    final titleController = TextEditingController(text: taskToEdit?.title ?? '');
    DateTime? selectedDate = taskToEdit?.dueDate;
    String selectedCategory = taskToEdit?.category ?? '';
    
    // Значение по умолчанию для ответственного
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
                
                // ВЫПАДАЮЩИЙ СПИСОК ОТВЕТСТВЕННЫХ
                DropdownButtonFormField<String>(
                  initialValue: selectedAssignee.isNotEmpty && !_employees.any((e) => e.name == selectedAssignee) ? null : (selectedAssignee.isEmpty ? '' : selectedAssignee),
                  decoration: const InputDecoration(
                    labelText: 'Ответственный',
                    prefixIcon: Icon(Icons.person_outline),
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<String>(
                      value: '',
                      child: Text('Не назначен', style: TextStyle(color: Colors.grey)),
                    ),
                    // Если сотрудника нет в списке (например, удалили), временно добавляем его, чтобы не было ошибки
                    if (selectedAssignee.isNotEmpty && !_employees.any((e) => e.name == selectedAssignee))
                      DropdownMenuItem<String>(value: selectedAssignee, child: Text(selectedAssignee)),
                    
                    ..._employees.map((emp) => DropdownMenuItem<String>(
                      value: emp.name,
                      child: Text('${emp.name} (${emp.position})'),
                    )),
                  ],
                  onChanged: (newValue) {
                    if (newValue != null) {
                      setStateDialog(() => selectedAssignee = newValue);
                    }
                  },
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
                  // Создание
                  final newTask = Task(title: title, dueDate: selectedDate, category: selectedCategory, assignee: selectedAssignee, status: 0);
                  await _db.insertTask(newTask);
                  try {
                    await Supabase.instance.client.from('tasks').insert({
                      'title': newTask.title, 'is_completed': newTask.isCompleted, 'due_date': newTask.dueDate?.toIso8601String(),
                      'category': newTask.category, 'user_id': Supabase.instance.client.auth.currentUser!.id,
                      'status': newTask.status, 'assignee': newTask.assignee,
                    });
                  } catch (e) { debugPrint('$e'); }
                } else {
                  // Редактирование
                  final updatedTask = taskToEdit.copyWith(title: title, dueDate: selectedDate, category: selectedCategory, assignee: selectedAssignee);
                  await _db.updateTask(updatedTask);
                  try {
                    await Supabase.instance.client.from('tasks').update({
                      'title': updatedTask.title, 'due_date': updatedTask.dueDate?.toIso8601String(),
                      'category': updatedTask.category, 'assignee': updatedTask.assignee,
                    }).eq('title', taskToEdit.title).eq('user_id', Supabase.instance.client.auth.currentUser!.id); 
                  } catch (e) { debugPrint('$e'); }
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
    try {
      await Supabase.instance.client.from('tasks').update({'is_completed': updatedTask.isCompleted, 'status': updatedTask.status}).eq('title', updatedTask.title).eq('user_id', Supabase.instance.client.auth.currentUser!.id);
    } catch (e) {}
    _loadTasks();
  }

  Future<void> _toggleTask(Task task) async {
    await _updateTaskStatus(task.copyWith(isCompleted: !task.isCompleted, status: !task.isCompleted ? 2 : 0));
  }

  Future<void> _deleteTask(Task task) async {
    if (task.id == null) return;
    await _db.deleteTask(task.id!);
    try { await Supabase.instance.client.from('tasks').delete().eq('title', task.title).eq('user_id', Supabase.instance.client.auth.currentUser!.id); } catch (e) {}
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
          IconButton(
            icon: const Icon(Icons.cloud_sync),
            onPressed: () async {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Скачиваем данные...')));
              try {
                final cloudData = await Supabase.instance.client.from('tasks').select();
                int addedCount = 0;
                for (var row in cloudData) {
                  final localTasks = await _db.getAllTasks();
                  if (!localTasks.any((t) => t.title == row['title'])) {
                    await _db.insertTask(Task(title: row['title'], isCompleted: row['is_completed'] ?? false, dueDate: row['due_date'] != null ? DateTime.parse(row['due_date']) : null, category: row['category'] ?? '', status: row['status'] ?? 0, assignee: row['assignee'] ?? ''));
                    addedCount++;
                  }
                }
                _loadTasks();
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Синхронизация завершена! Добавлено: $addedCount')));
              } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка: $e'))); }
            },
          ),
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
                            child: CheckboxListTile(
                              tileColor: isOverdue ? Colors.red.shade100.withOpacity(0.5) : null,
                              activeColor: isOverdue ? Colors.red : null,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              title: Row(
                                children: [
                                  Expanded(child: Text(task.title, style: TextStyle(decoration: task.isCompleted ? TextDecoration.lineThrough : null, color: task.isCompleted ? Colors.grey : null))),
                                  IconButton(
                                    icon: const Icon(Icons.edit, size: 20, color: Colors.grey),
                                    onPressed: () => _showAddEditDialog(task),
                                  ),
                                ],
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (task.category.isNotEmpty) Text('Категория: ${task.category}', style: const TextStyle(fontSize: 12, color: Colors.blueGrey)),
                                  if (task.assignee.isNotEmpty) Text('Ответственный: ${task.assignee}', style: const TextStyle(fontSize: 12, color: Colors.indigo)),
                                  if (task.dueDate != null) Text('Дедлайн: ${DateFormat('dd.MM.yyyy').format(task.dueDate!)}', style: TextStyle(fontSize: 12, color: isOverdue ? Colors.red.shade900 : Colors.grey, fontWeight: isOverdue ? FontWeight.bold : FontWeight.normal)),
                                ],
                              ),
                              value: task.isCompleted,
                              onChanged: (_) => _toggleTask(task),
                            ),
                          ),
                        );
                      },
                    ),
      floatingActionButton: FloatingActionButton(onPressed: () => _showAddEditDialog(), child: const Icon(Icons.add)),
    );
  }
}