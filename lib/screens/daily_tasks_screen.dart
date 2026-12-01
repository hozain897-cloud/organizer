import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:shared_preferences/shared_preferences.dart';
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

  // Переменные для Месяца
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;

  // Переменные для Недели
  late DateTime _currentWeekStart;
  late List<DateTime> _weekDays;

  // Переключатель видов (true = Месяц, false = Неделя)
  bool _isMonthView = true;

  @override
  void initState() {
    super.initState();
    _selectedDay = _focusedDay;
    _currentWeekStart = _getStartOfWeek(DateTime.now());
    _updateWeekDays();
    _loadViewPreference();
    _loadTasks();
  }

  // --- РАБОТА С ПАМЯТЬЮ УСТРОЙСТВА ---
  Future<void> _loadViewPreference() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _isMonthView = prefs.getBool('isMonthView') ?? true;
    });
  }

  Future<void> _toggleView() async {
    setState(() {
      _isMonthView = !_isMonthView;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isMonthView', _isMonthView);
  }

  // --- ЛОГИКА НЕДЕЛИ ---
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

  // --- ЗАГРУЗКА ДАННЫХ ---
  Future<void> _loadTasks() async {
    setState(() => _isLoading = true);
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
        title: Text('Задача на ${DateFormat('dd.MM.yyyy').format(day)}'),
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

              final newTask = Task(title: title, dueDate: day, status: 0, isPlannerTask: true);
              await _db.insertTask(newTask);
              
              try {
                await Supabase.instance.client.from('tasks').insert({
                  'title': newTask.title, 'is_completed': newTask.isCompleted, 
                  'due_date': newTask.dueDate?.toIso8601String(), 'category': '',
                  'user_id': Supabase.instance.client.auth.currentUser!.id, 
                  'status': newTask.status, 'assignee': '', 'is_planner_task': true,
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

  // --- ОТРИСОВКА ЯЧЕЙКИ ДЛЯ КАЛЕНДАРЯ (МЕСЯЦ) ---
  Widget _buildCalendarCell(BuildContext context, DateTime day, List<Task> dayTasks, {required bool isToday, required bool isSelected}) {
    return Container(
      margin: const EdgeInsets.all(2.0),
      decoration: BoxDecoration(
        color: isSelected ? Colors.indigo.shade50 : (isToday ? Colors.indigo.shade50 : Colors.transparent),
        border: Border.all(color: isSelected ? Colors.indigo : Colors.grey.shade300, width: isSelected ? 2 : 1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 4.0, top: 4.0),
                child: Text(day.day.toString(), style: TextStyle(fontWeight: (isToday || isSelected) ? FontWeight.bold : FontWeight.normal, color: isSelected ? Colors.indigo : Colors.black87, fontSize: 12)),
              ),
              InkWell(
                onTap: () => _showAddTaskForDayDialog(day),
                child: const Padding(padding: EdgeInsets.only(right: 4.0, top: 2.0), child: Icon(Icons.add, size: 14, color: Colors.grey)),
              ),
            ],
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
          // КНОПКА ПЕРЕКЛЮЧЕНИЯ ВИДА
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
    );
  }

  // --- ВИД: МЕСЯЦ ---
  Widget _buildMonthView() {
    // Оборачиваем календарь в SingleChildScrollView, чтобы не было переполнения
    return SingleChildScrollView(
      child: TableCalendar<Task>(
        firstDay: DateTime.utc(2020, 1, 1),
        lastDay: DateTime.utc(2030, 12, 31),
        focusedDay: _focusedDay,
        selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
        locale: 'ru_RU',
        rowHeight: 85, // Уменьшили высоту ячейки, чтобы влезало больше
        headerStyle: const HeaderStyle(formatButtonVisible: false, titleCentered: true, titleTextStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        calendarStyle: const CalendarStyle(outsideDaysVisible: false),
        calendarBuilders: CalendarBuilders(
          defaultBuilder: (context, day, focusedDay) => _buildCalendarCell(context, day, _getTasksForDay(day), isToday: false, isSelected: false),
          todayBuilder: (context, day, focusedDay) => _buildCalendarCell(context, day, _getTasksForDay(day), isToday: true, isSelected: false),
          selectedBuilder: (context, day, focusedDay) => _buildCalendarCell(context, day, _getTasksForDay(day), isToday: false, isSelected: true),
        ),
        onDaySelected: (selectedDay, focusedDay) {
          setState(() { _selectedDay = selectedDay; _focusedDay = focusedDay; });
        },
        onPageChanged: (focusedDay) { _focusedDay = focusedDay; },
      ),
    );
  }

  // --- ВИД: НЕДЕЛЯ (Колонки) ---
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
    );
  }
}