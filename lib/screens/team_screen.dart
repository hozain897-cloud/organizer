import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../database/db_helper.dart';
import '../models/department.dart';
import '../models/employee.dart';

class TeamScreen extends StatefulWidget {
  const TeamScreen({super.key});

  @override
  State<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends State<TeamScreen> {
  final DbHelper _db = DbHelper.instance;
  List<Department> _departments = [];
  List<Employee> _employees = [];
  bool _isLoading = true;

  StreamSubscription<List<Map<String, dynamic>>>? _departmentsSubscription;
  StreamSubscription<List<Map<String, dynamic>>>? _employeesSubscription;

  @override
  void initState() {
    super.initState();
    _loadData();
    _subscribeToRealtime();
  }

  @override
  void dispose() {
    _departmentsSubscription?.cancel();
    _employeesSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final deps = await _db.getAllDepartments();
      final emps = await _db.getAllEmployees();
      setState(() {
        _departments = deps;
        _employees = emps;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Ошибка загрузки данных: $e');
      setState(() => _isLoading = false);
    }
  }

  void _subscribeToRealtime() {
    _departmentsSubscription?.cancel();
    _departmentsSubscription = Supabase.instance.client
        .from('departments')
        .stream(primaryKey: ['id'])
        .listen((data) async {
          final updatedDepartments = data.map((json) => Department(
            id: json['id'],
            name: json['name'],
          )).toList();
          await _db.replaceAllDepartments(updatedDepartments);
          _loadData();
        });

    _employeesSubscription?.cancel();
    _employeesSubscription = Supabase.instance.client
        .from('employees')
        .stream(primaryKey: ['id'])
        .listen((data) async {
          final updatedEmployees = data.map((json) => Employee(
            id: json['id'],
            name: json['name'],
            position: json['position'] ?? '',
            departmentId: json['department_id'],
          )).toList();
          await _db.replaceAllEmployees(updatedEmployees);
          _loadData();
        });
  }

  void _showAddDepartmentDialog() {
    final controller = TextEditingController();
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setStateDialog) {
          return AlertDialog(
            title: const Text('Новый отдел'),
            content: TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Название (например, IT)'),
            ),
            actions: [
              TextButton(
                onPressed: isSaving ? null : () => Navigator.pop(dialogContext),
                child: const Text('Отмена'),
              ),
              ElevatedButton(
                onPressed: isSaving ? null : () async {
                  final name = controller.text.trim();
                  if (name.isEmpty) return;

                  setStateDialog(() => isSaving = true);

                  try {
                    await _db.insertDepartment(name);
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка БД (возможно, такой отдел уже есть): $e')));
                    }
                    setStateDialog(() => isSaving = false);
                    return;
                  }

                  try {
                    await Supabase.instance.client.from('departments').insert({
                      'name': name,
                      'user_id': Supabase.instance.client.auth.currentUser!.id,
                    });
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка облака (проверьте SQL): $e')));
                    }
                  }

                  if (mounted) {
                    Navigator.pop(dialogContext);
                    _loadData();
                  }
                },
                child: isSaving
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Сохранить'),
              ),
            ],
          );
        }
      ),
    );
  }

  void _showAddEmployeeDialog() {
    final nameController = TextEditingController();
    final posController = TextEditingController();
    int? selectedDeptId = _departments.isNotEmpty ? _departments.first.id : null;
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setStateDialog) => AlertDialog(
          title: const Text('Новый сотрудник'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(hintText: 'ФИО'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: posController,
                  decoration: const InputDecoration(hintText: 'Должность'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: selectedDeptId,
                  decoration: const InputDecoration(labelText: 'Отдел'),
                  items: _departments.map((d) => DropdownMenuItem<int>(
                    value: d.id, 
                    child: Text(d.name)
                  )).toList(),
                  onChanged: isSaving ? null : (val) => setStateDialog(() => selectedDeptId = val),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.pop(dialogContext),
              child: const Text('Отмена'),
            ),
            ElevatedButton(
              onPressed: isSaving ? null : () async {
                final name = nameController.text.trim();
                if (name.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Введите ФИО сотрудника!')));
                  return;
                }

                setStateDialog(() => isSaving = true);

                final emp = Employee(
                  name: name,
                  position: posController.text.trim(),
                  departmentId: selectedDeptId,
                );

                try {
                  await _db.insertEmployee(emp);
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка БД: $e')));
                  }
                  setStateDialog(() => isSaving = false);
                  return;
                }

                try {
                  await Supabase.instance.client.from('employees').insert({
                    'name': emp.name,
                    'position': emp.position,
                    'department_id': emp.departmentId,
                    'user_id': Supabase.instance.client.auth.currentUser!.id,
                  });
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка синхронизации: $e')));
                  }
                }
                
                if (mounted) {
                  Navigator.pop(dialogContext);
                  _loadData();
                }
              },
              child: isSaving
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Добавить'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Моя команда'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Сотрудники', icon: Icon(Icons.people)),
              Tab(text: 'Отделы', icon: Icon(Icons.business)),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // Вкладка Сотрудники
            Scaffold(
              body: _employees.isEmpty
                  ? const Center(child: Text('Нет сотрудников.\nНажмите + чтобы добавить.', textAlign: TextAlign.center))
                  : ListView.builder(
                      itemCount: _employees.length,
                      itemBuilder: (context, index) {
                        final emp = _employees[index];
                        final dept = _departments.firstWhere(
                          (d) => d.id == emp.departmentId, 
                          orElse: () => Department(name: 'Без отдела')
                        );
                        return ListTile(
                          leading: const CircleAvatar(child: Icon(Icons.person)),
                          title: Text(emp.name),
                          subtitle: Text('${emp.position} • ${dept.name}'),
                        );
                      },
                    ),
              floatingActionButton: FloatingActionButton(
                onPressed: _showAddEmployeeDialog,
                child: const Icon(Icons.person_add),
              ),
            ),
            // Вкладка Отделы
            Scaffold(
              body: _departments.isEmpty
                  ? const Center(child: Text('Нет отделов.\nНажмите + чтобы добавить.', textAlign: TextAlign.center))
                  : ListView.builder(
                      itemCount: _departments.length,
                      itemBuilder: (context, index) {
                        final dept = _departments[index];
                        return ListTile(
                          leading: const Icon(Icons.business, color: Colors.indigo),
                          title: Text(dept.name),
                        );
                      },
                    ),
              floatingActionButton: FloatingActionButton(
                onPressed: _showAddDepartmentDialog,
                child: const Icon(Icons.add_business),
              ),
            ),
          ],
        ),
      ),
    );
  }
}