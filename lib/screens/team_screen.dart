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

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final deps = await _db.getAllDepartments();
    final emps = await _db.getAllEmployees();
    setState(() { _departments = deps; _employees = emps; _isLoading = false; });
  }

  // УНИВЕРСАЛЬНЫЙ ДИАЛОГ ОТДЕЛА
  void _showAddEditDepartmentDialog([Department? deptToEdit]) {
    final controller = TextEditingController(text: deptToEdit?.name ?? '');
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(deptToEdit == null ? 'Новый отдел' : 'Редактировать отдел'),
        content: TextField(controller: controller, autofocus: true, decoration: const InputDecoration(hintText: 'Название (например, IT)')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Отмена')),
          ElevatedButton(
            onPressed: () async {
              final name = controller.text.trim();
              if (name.isEmpty) return;
              Navigator.pop(dialogContext);
              try {
                if (deptToEdit == null) {
                  await _db.insertDepartment(name);
                  try { await Supabase.instance.client.from('departments').insert({'name': name, 'user_id': Supabase.instance.client.auth.currentUser!.id}); } catch (e) {}
                } else {
                  await _db.updateDepartment(deptToEdit.copyWith(name: name));
                  try { await Supabase.instance.client.from('departments').update({'name': name}).eq('id', deptToEdit.id!).eq('user_id', Supabase.instance.client.auth.currentUser!.id); } catch (e) {}
                }
                _loadData();
              } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка: $e'))); }
            },
            child: Text(deptToEdit == null ? 'Добавить' : 'Сохранить'),
          ),
        ],
      ),
    );
  }

  // УНИВЕРСАЛЬНЫЙ ДИАЛОГ СОТРУДНИКА
  void _showAddEditEmployeeDialog([Employee? empToEdit]) {
    final nameController = TextEditingController(text: empToEdit?.name ?? '');
    final posController = TextEditingController(text: empToEdit?.position ?? '');
    int? selectedDeptId = empToEdit?.departmentId ?? (_departments.isNotEmpty ? _departments.first.id : null);

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setStateDialog) => AlertDialog(
          title: Text(empToEdit == null ? 'Новый сотрудник' : 'Редактировать сотрудника'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nameController, decoration: const InputDecoration(hintText: 'ФИО')),
                const SizedBox(height: 8),
                TextField(controller: posController, decoration: const InputDecoration(hintText: 'Должность')),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: selectedDeptId,
                  decoration: const InputDecoration(labelText: 'Отдел'),
                  items: _departments.map((d) => DropdownMenuItem<int>(value: d.id, child: Text(d.name))).toList(),
                  onChanged: (val) => setStateDialog(() => selectedDeptId = val),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Отмена')),
            ElevatedButton(
              onPressed: () async {
                final name = nameController.text.trim();
                if (name.isEmpty) return;
                Navigator.pop(dialogContext);

                final emp = Employee(id: empToEdit?.id, name: name, position: posController.text.trim(), departmentId: selectedDeptId);
                try {
                  if (empToEdit == null) {
                    await _db.insertEmployee(emp);
                    try { await Supabase.instance.client.from('employees').insert({'name': emp.name, 'position': emp.position, 'department_id': emp.departmentId, 'user_id': Supabase.instance.client.auth.currentUser!.id}); } catch (e) {}
                  } else {
                    await _db.updateEmployee(emp);
                    try { await Supabase.instance.client.from('employees').update({'name': emp.name, 'position': emp.position, 'department_id': emp.departmentId}).eq('id', emp.id!).eq('user_id', Supabase.instance.client.auth.currentUser!.id); } catch (e) {}
                  }
                  _loadData();
                } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка: $e'))); }
              },
              child: Text(empToEdit == null ? 'Добавить' : 'Сохранить'),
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
            Scaffold(
              body: _employees.isEmpty
                  ? const Center(child: Text('Нет сотрудников.'))
                  : ListView.builder(
                      itemCount: _employees.length,
                      itemBuilder: (context, index) {
                        final emp = _employees[index];
                        final dept = _departments.firstWhere((d) => d.id == emp.departmentId, orElse: () => Department(name: 'Без отдела'));
                        return ListTile(
                          leading: const CircleAvatar(child: Icon(Icons.person)),
                          title: Text(emp.name),
                          subtitle: Text('${emp.position} • ${dept.name}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(icon: const Icon(Icons.edit, color: Colors.blue), onPressed: () => _showAddEditEmployeeDialog(emp)),
                              IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () async { await _db.deleteEmployee(emp.id!); _loadData(); }),
                            ],
                          ),
                        );
                      },
                    ),
              floatingActionButton: FloatingActionButton(onPressed: () => _showAddEditEmployeeDialog(), child: const Icon(Icons.person_add)),
            ),
            Scaffold(
              body: _departments.isEmpty
                  ? const Center(child: Text('Нет отделов.'))
                  : ListView.builder(
                      itemCount: _departments.length,
                      itemBuilder: (context, index) {
                        final dept = _departments[index];
                        return ListTile(
                          leading: const Icon(Icons.business, color: Colors.indigo),
                          title: Text(dept.name),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(icon: const Icon(Icons.edit, color: Colors.blue), onPressed: () => _showAddEditDepartmentDialog(dept)),
                              IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () async { await _db.deleteDepartment(dept.id!); _loadData(); }),
                            ],
                          ),
                        );
                      },
                    ),
              floatingActionButton: FloatingActionButton(onPressed: () => _showAddEditDepartmentDialog(), child: const Icon(Icons.add_business)),
            ),
          ],
        ),
      ),
    );
  }
}