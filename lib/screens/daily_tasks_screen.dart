import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../database/db_helper.dart';
import '../models/task.dart';
import 'day_tasks_screen.dart';
import '../services/sync_service.dart';

class DailyTasksScreen extends StatefulWidget {
  const DailyTasksScreen({super.key});

  @override
  State<DailyTasksScreen> createState() => _DailyTasksScreenState();
}

class _DailyTasksScreenState extends State<DailyTasksScreen> {
  final DbHelper _db = DbHelper.instance;
  List<Task> _allTasks = [];
  bool _isLoading = true;
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;
  late DateTime _currentWeekStart;
  late List<DateTime> _weekDays;
  bool _isMonthView = true;

  StreamSubscription<SyncEvent>? _syncSub;

  @override
  void initState() {
    super.initState();
    _selectedDay = _focusedDay;
    _currentWeekStart = _getStartOfWeek(DateTime.now());
    _updateWeekDays();
    _loadViewPreference();
    _loadTasks();

    _syncSub = SyncService.instance.dataChanged.listen((event) {
      if (event.table == SyncTable.tasks || event.table == SyncTable.subtasks) {
        _loadTasks();
      }
    });
  }

  @override
  void dispose() {
    _syncSub?.cancel();
    super.dispose();
  }

  Future<void> _loadViewPreference() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _isMonthView = prefs.getBool('isMonthView') ?? true;
      });
    }
  }

  Future<void> _toggleView() async {
    setState(() {
      _isMonthView = !_isMonthView;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isMonthView', _isMonthView);
  }

  DateTime _getStartOfWeek(DateTime date) {
    final start = date.subtract(Duration(days: date.weekday - 1));
    return DateTime(start.year, start.month, start.day);
  }

  void _updateWeekDays() {
    _weekDays = List.generate(7, (index) => _currentWeekStart.add(Duration(days: index)));
  }

  void _nextWeek() => setState(() { _currentWeekStart = _currentWeekStart.add(const Duration(days: 7)); _updateWeekDays(); });
  void _previousWeek() => setState(() { _currentWeekStart = _currentWeekStart.subtract(const Duration(days: 7)); _updateWeekDays(); });
  void _goToCurrentWeek() => setState(() { _currentWeekStart = _getStartOfWeek(DateTime.now()); _updateWeekDays(); });

  Future<void> _loadTasks() async {
    if (mounted) setState(() => _isLoading = true);
    final tasks = await _db.getAllTasks(isPlannerTask: true);
    if (mounted) setState(() {
      _allTasks = tasks;
      _isLoading = false;
    });
  }

  // ОБНОВЛЕНО: Теперь синхронизирует и задачи, и подзадачи
  Future<void> _manualSync() async {
    if (!SyncService.instance.isOnline) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Нет интернета')));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Синхронизация...')));
    
    try {
<<<<<<< HEAD
      await SyncService.instance.pullSubtasks();
      
=======
      // 1. Синхронизируем подзадачи
      await SyncService.instance.pullSubtasks();
      
      // 2. Синхронизируем задачи планера
>>>>>>> 3d48e835c76079c34a205dbda53b7645471e98c2
      final cloudTasks = await Supabase.instance.client.from('tasks').select();
      final plannerTasks = cloudTasks
          .where((json) => json['is_planner_task'] == true)
          .map((json) => Task(
                id: json['id'],
                title: json['title'],
                isCompleted: json['is_completed'] ?? false,
                dueDate: json['due_date'] != null ? DateTime.parse(json['due_date']) : null,
                category: json['category'] ?? '',
                status: json['status'] ?? 0,
                assignee: json['assignee'] ?? '',
                isPlannerTask: true,
                createdAt: json['created_at'] != null ? DateTime.parse(json['created_at']) : null,
              ))
          .toList();
      await _db.syncTasks(plannerTasks, true);
      
      _loadTasks();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Синхронизировано: ${plannerTasks.length} задач и подзадачи')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка: $e')));
      }
    }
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
    final updated = task.copyWith(isCompleted: !task.isCompleted, status: !task.isCompleted ? 2 : 0);
    await _db.updateTask(updated);
    final data = {'is_completed': updated.isCompleted, 'status': updated.status};
    if (SyncService.instance.isOnline) {
      try { await Supabase.instance.client.from('tasks').update(data).eq('title', task.title).eq('user_id', Supabase.instance.client.auth.currentUser!.id); } catch (e) {}
    } else {
      await _db.addToSyncQueue('tasks', 'update', data, 'title', task.title);
    }
    _loadTasks();
  }

  void _showQuickAddTaskDialog() {
    final targetDay = _selectedDay ?? _focusedDay;
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Задача на ${DateFormat('dd.MM.yyyy').format(targetDay)}'),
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
                dueDate: targetDay,
                status: 0,
                isPlannerTask: true,
                createdAt: DateTime.now(),
              );
              await _db.insertTask(newTask);
              final data = {
                'title': newTask.title,
                'is_completed': newTask.isCompleted,
                'due_date': newTask.dueDate?.toIso8601String(),
                'category': '',
                'user_id': Supabase.instance.client.auth.currentUser!.id,
                'status': newTask.status,
                'assignee': '',
                'is_planner_task': true,
                'created_at': newTask.createdAt?.toIso8601String(),
              };
              if (SyncService.instance.isOnline) {
                try { await Supabase.instance.client.from('tasks').insert(data); } catch (e) {
                  debugPrint('$e');
                  await _db.addToSyncQueue('tasks', 'insert', data, '', '');
                }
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

  void _openFullDayView(DateTime day) {
    Navigator.push(context, MaterialPageRoute(builder: (context) => DayTasksScreen(day: day))).then((_) => _loadTasks());
  }

  Widget _buildCalendarCell(BuildContext context, DateTime day, List<Task> dayTasks, {required bool isToday, required bool isSelected}) {
    return GestureDetector(
      onDoubleTap: () => _openFullDayView(day),
      child: Container(
        margin: const EdgeInsets.all(2.0),
        decoration: BoxDecoration(
          color: isSelected ? Colors.indigo.shade50 : (isToday ? Colors.indigo.shade50 : Colors.transparent),
          border: Border.all(color: isSelected ? Colors.indigo : Colors.grey.shade300, width: isSelected ? 2 : 1),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4.0, top: 4.0, right: 4.0),
              child: Text(day.day.toString(), style: TextStyle(fontWeight: (isToday || isSelected) ? FontWeight.bold : FontWeight.normal, color: isSelected ? Colors.indigo : Colors.black87, fontSize: 12)),
            ),
            const Divider(height: 1, thickness: 1),
            Expanded(
              child: ListView.builder(
                physics: const NeverScrollableScrollPhysics(),
                itemCount: dayTasks.length > 2 ? 2 : dayTasks.length,
                itemBuilder: (context, index) {
                  final task = dayTasks[index];
                  return InkWell(
                    onTap: () => _toggleTask(task),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
                      decoration: BoxDecoration(color: task.isCompleted ? Colors.grey.shade300 : Colors.blue.shade100, borderRadius: BorderRadius.circular(2)),
                      child: Text(task.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 9, decoration: task.isCompleted ? TextDecoration.lineThrough : null, color: task.isCompleted ? Colors.grey.shade600 : Colors.black87)),
                    ),
                  );
                },
              ),
            ),
            if (dayTasks.length > 2)
              Padding(padding: const EdgeInsets.only(bottom: 2), child: Text('+${dayTasks.length - 2}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 9, color: Colors.grey, fontWeight: FontWeight.bold))),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: _isMonthView
            ? const Text('Планер (Месяц)')
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(icon: const Icon(Icons.chevron_left), onPressed: _previousWeek),
                  Text('${DateFormat('dd.MM').format(_weekDays.first)} - ${DateFormat('dd.MM').format(_weekDays.last)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  IconButton(icon: const Icon(Icons.chevron_right), onPressed: _nextWeek),
                ],
              ),
        actions: [
          IconButton(icon: const Icon(Icons.cloud_sync), tooltip: 'Синхронизировать', onPressed: _manualSync),
          IconButton(
            icon: Icon(_isMonthView ? Icons.view_week : Icons.calendar_view_month),
            tooltip: _isMonthView ? 'Вид: Неделя' : 'Вид: Месяц',
            onPressed: _toggleView,
          ),
          if (!_isMonthView)
            IconButton(icon: const Icon(Icons.today), tooltip: 'Текущая неделя', onPressed: _goToCurrentWeek),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _isMonthView
              ? _buildMonthView()
              : _buildWeekView(),
      floatingActionButton: FloatingActionButton(
        onPressed: _showQuickAddTaskDialog,
        child: const Icon(Icons.add),
      ),
    );
  }

  // ДИНАМИЧЕСКАЯ ВЫСОТА С ЗАПОЛНЕНИЕМ ЭКРАНА
  Widget _buildMonthView() {
    return LayoutBuilder(
      builder: (context, constraints) {
        const headerHeight = 90.0;
        const verticalPadding = 16.0;
        final availableHeight = constraints.maxHeight - headerHeight - verticalPadding;
        final rowHeight = (availableHeight / 6).clamp(50.0, double.infinity);

<<<<<<< HEAD
        return SizedBox(
          height: constraints.maxHeight, // <-- РАСТЯГИВАЕМ НА ВСЮ ДОСТУПНУЮ ВЫСОТУ
          child: TableCalendar<Task>(
            key: ValueKey(_allTasks.length),
            firstDay: DateTime.utc(2020, 1, 1),
            lastDay: DateTime.utc(2030, 12, 31),
            focusedDay: _focusedDay,
            selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
            locale: 'ru_RU',
            startingDayOfWeek: StartingDayOfWeek.monday,
            rowHeight: rowHeight,
            headerStyle: const HeaderStyle(formatButtonVisible: false, titleCentered: true, titleTextStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            calendarStyle: const CalendarStyle(outsideDaysVisible: false),
            calendarBuilders: CalendarBuilders(
              defaultBuilder: (context, day, focusedDay) => _buildCalendarCell(context, day, _getTasksForDay(day), isToday: false, isSelected: false),
              todayBuilder: (context, day, focusedDay) => _buildCalendarCell(context, day, _getTasksForDay(day), isToday: true, isSelected: false),
              selectedBuilder: (context, day, focusedDay) => _buildCalendarCell(context, day, _getTasksForDay(day), isToday: false, isSelected: true),
            ),
            onDaySelected: (selectedDay, focusedDay) {
              setState(() {
                _selectedDay = selectedDay;
                _focusedDay = focusedDay;
              });
            },
            onPageChanged: (focusedDay) {
              _focusedDay = focusedDay;
            },
          ),
=======
        return TableCalendar<Task>(
          firstDay: DateTime.utc(2020, 1, 1),
          lastDay: DateTime.utc(2030, 12, 31),
          focusedDay: _focusedDay,
          selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
          locale: 'ru_RU',
          startingDayOfWeek: StartingDayOfWeek.monday,
          rowHeight: rowHeight,
          headerStyle: const HeaderStyle(formatButtonVisible: false, titleCentered: true, titleTextStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          calendarStyle: const CalendarStyle(outsideDaysVisible: false),
          calendarBuilders: CalendarBuilders(
            defaultBuilder: (context, day, focusedDay) => _buildCalendarCell(context, day, _getTasksForDay(day), isToday: false, isSelected: false),
            todayBuilder: (context, day, focusedDay) => _buildCalendarCell(context, day, _getTasksForDay(day), isToday: true, isSelected: false),
            selectedBuilder: (context, day, focusedDay) => _buildCalendarCell(context, day, _getTasksForDay(day), isToday: false, isSelected: true),
          ),
          onDaySelected: (selectedDay, focusedDay) {
            setState(() {
              _selectedDay = selectedDay;
              _focusedDay = focusedDay;
            });
          },
          onPageChanged: (focusedDay) {
            _focusedDay = focusedDay;
          },
>>>>>>> 3d48e835c76079c34a205dbda53b7645471e98c2
        );
      },
    );
  }

  Widget _buildWeekView() {
    final dayNames = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.all(8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: List.generate(7, (index) {
          final day = _weekDays[index];
          final dayTasks = _getTasksForDay(day);
          final isToday = DateTime.now().day == day.day && DateTime.now().month == day.month && DateTime.now().year == day.year;

          return Container(
            width: 220,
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
                      Text(dayNames[index], style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: isToday ? Colors.indigo : Colors.black87)),
                      Text(DateFormat('dd.MM').format(day), style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Flexible(
                  child: dayTasks.isEmpty
                      ? const Padding(padding: EdgeInsets.all(16.0), child: Center(child: Text('Нет задач', style: TextStyle(color: Colors.grey))))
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
                                title: Text(task.title, style: TextStyle(fontSize: 13, decoration: task.isCompleted ? TextDecoration.lineThrough : null, color: task.isCompleted ? Colors.grey : null)),
                                trailing: Checkbox(value: task.isCompleted, onChanged: (_) => _toggleTask(task)),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}