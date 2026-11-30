import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../database/db_helper.dart';
import '../models/task.dart';

class DailyTasksScreen extends StatefulWidget {
  const DailyTasksScreen({super.key});

  @override
  State<DailyTasksScreen> createState() => _DailyTasksScreenState();
}

class _DailyTasksScreenState extends State<DailyTasksScreen> {
  final DbHelper _db = DbHelper.instance;
  List<Task> _allTasks = [];
  bool _isLoading = true;

  late DateTime _currentWeekStart;
  late List<DateTime> _weekDays;

  @override
  void initState() {
    super.initState();
    // Устанавливаем начало текущей недели (понедельник)
    _currentWeekStart = _getStartOfWeek(DateTime.now());
    _updateWeekDays();
    _loadTasks();
  }

  // Вспомогательная функция: находит понедельник для любой даты
  DateTime _getStartOfWeek(DateTime date) {
    final start = date.subtract(Duration(days: date.weekday - 1));
    return DateTime(start.year, start.month, start.day);
  }

  // Обновляет список из 7 дней на основе _currentWeekStart
  void _updateWeekDays() {
    _weekDays = List.generate(7, (index) => _currentWeekStart.add(Duration(days: index)));
  }

  // Переключение на следующую неделю
  void _nextWeek() {
    setState(() {
      _currentWeekStart = _currentWeekStart.add(const Duration(days: 7));
      _updateWeekDays();
    });
  }

  // Переключение на предыдущую неделю
  void _previousWeek() {
    setState(() {
      _currentWeekStart = _currentWeekStart.subtract(const Duration(days: 7));
      _updateWeekDays();
    });
  }

  // Возврат к текущей неделе
  void _goToCurrentWeek() {
    setState(() {
      _currentWeekStart = _getStartOfWeek(DateTime.now());
      _updateWeekDays();
    });
  }

  Future<void> _loadTasks() async {
    setState(() => _isLoading = true);
    // ЗАПРАШИВАЕМ ТОЛЬКО ПЛАНЕРНЫЕ ЗАДАЧИ (isPlannerTask: true)
    final tasks = await _db.getAllTasks(isPlannerTask: true);
    setState(() {
      _allTasks = tasks;
      _isLoading = false;
    });
  }

  List<Task> _getTasksForDay(DateTime day) {
    return _allTasks.where((task) {
      if (task.dueDate == null) return false;
      return task.dueDate!.year == day.year &&
             task.dueDate!.month == day.month &&
             task.dueDate!.day == day.day;
    }).toList();
  }

  Future<void> _toggleTask(Task task) async {
    final updated = task.copyWith(
      isCompleted: !task.isCompleted,
      status: !task.isCompleted ? 2 : 0,
    );
    await _db.updateTask(updated);
    try {
      await Supabase.instance.client.from('tasks').update({
        'is_completed': updated.isCompleted,
        'status': updated.status,
      }).eq('title', task.title).eq('user_id', Supabase.instance.client.auth.currentUser!.id);
    } catch (e) {}
    _loadTasks();
  }

  void _showAddTaskForDayDialog(DateTime day) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Задача на ${DateFormat('dd.MM').format(day)}'),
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
                title: title,
                dueDate: day,
                status: 0,
                isPlannerTask: true,
              );
              
              await _db.insertTask(newTask);
              
              try {
                await Supabase.instance.client.from('tasks').insert({
                  'title': newTask.title,
                  'is_completed': newTask.isCompleted,
                  'due_date': newTask.dueDate?.toIso8601String(),
                  'category': '',
                  'user_id': Supabase.instance.client.auth.currentUser!.id,
                  'status': newTask.status,
                  'assignee': '',
                  'is_planner_task': true,
                });
              } catch (e) { debugPrint('$e'); }
              
              _loadTasks();
            },
            child: const Text('Добавить'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    final dayNames = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
    
    // Форматируем заголовок недели (например: 30.11 - 06.12)
    final endOfWeek = _weekDays.last;
    final weekRangeText = '${DateFormat('dd.MM').format(_currentWeekStart)} - ${DateFormat('dd.MM.yyyy').format(endOfWeek)}';

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        // НАВИГАЦИЯ ПО НЕДЕЛЯМ В ЗАГОЛОВКЕ
        title: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left),
              tooltip: 'Предыдущая неделя',
              onPressed: _previousWeek,
            ),
            Text(
              weekRangeText,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              tooltip: 'Следующая неделя',
              onPressed: _nextWeek,
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.today),
            tooltip: 'Текущая неделя',
            onPressed: _goToCurrentWeek,
          ),
        ],
      ),
      body: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.all(8.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: List.generate(7, (index) {
            final day = _weekDays[index];
            final dayTasks = _getTasksForDay(day);
            final isToday = DateTime.now().day == day.day && 
                            DateTime.now().month == day.month && 
                            DateTime.now().year == day.year;

            return Container(
              width: 220, // Немного сузил колонки, чтобы больше влезало на экран
              margin: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: isToday ? Colors.indigo.shade50 : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(12),
                border: isToday ? Border.all(color: Colors.indigo, width: 2) : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          dayNames[index], 
                          style: TextStyle(
                            fontWeight: FontWeight.bold, 
                            fontSize: 16, 
                            color: isToday ? Colors.indigo : Colors.black87
                          )
                        ),
                        Text(
                          DateFormat('dd.MM').format(day), 
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade600)
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Flexible(
                    child: dayTasks.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.all(16.0), 
                            child: Center(child: Text('Нет задач', style: TextStyle(color: Colors.grey)))
                          )
                        : ListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: dayTasks.length,
                            itemBuilder: (context, i) {
                              final task = dayTasks[i];
                              return Card(
                                margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                child: ListTile(
                                  dense: true,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                                  title: Text(
                                    task.title, 
                                    style: TextStyle(
                                      fontSize: 13,
                                      decoration: task.isCompleted ? TextDecoration.lineThrough : null, 
                                      color: task.isCompleted ? Colors.grey : null
                                    )
                                  ),
                                  trailing: Checkbox(
                                    value: task.isCompleted, 
                                    onChanged: (_) => _toggleTask(task)
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: TextButton.icon(
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Добавить', style: TextStyle(fontSize: 12)),
                      onPressed: () => _showAddTaskForDayDialog(day),
                    ),
                  ),
                ],
              ),
            );
          }),
        ),
      ),
    );
  }
}