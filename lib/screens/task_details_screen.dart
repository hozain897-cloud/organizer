import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';
import '../database/db_helper.dart';
import '../models/task.dart';
import '../models/subtask.dart';
import '../models/employee.dart';
import '../services/sync_service.dart';
import '../services/auth_service.dart';

class TaskDetailsScreen extends StatefulWidget {
  final Task task;

  const TaskDetailsScreen({super.key, required this.task});

  @override
  State<TaskDetailsScreen> createState() => _TaskDetailsScreenState();
}

class _TaskDetailsScreenState extends State<TaskDetailsScreen> {
  final DbHelper _db = DbHelper.instance;
  List<Subtask> _subtasks = [];
  List<Employee> _employees = [];
  bool _isLoading = true;
  final TextEditingController _subtaskController = TextEditingController();
  String _newSubtaskAssignee = '';
  DateTime? _newSubtaskDueDate;

  StreamSubscription<SyncEvent>? _syncSub;

  @override
  void initState() {
    super.initState();
    _loadData();
    SyncService.instance.pullSubtasks();

    _syncSub = SyncService.instance.dataChanged.listen((event) {
      if (event.table == SyncTable.subtasks) {
        _loadData();
      }
    });
  }

  @override
  void dispose() {
    _syncSub?.cancel();
    super.dispose();
  }

  Future<void> _loadData() async {
    if (mounted) setState(() => _isLoading = true);
    final subs = await _db.getSubtasksForTask(widget.task.id!, taskTitle: widget.task.title);
    final emps = await _db.getAllEmployees();
    if (mounted) setState(() {
      _subtasks = subs;
      _employees = emps;
      _isLoading = false;
    });
  }

  double _calculateProgress(Subtask sub) {
    if (sub.isCompleted) return 1.0;
    if (sub.createdAt == null || sub.dueDate == null) return 0.0;
    final total = sub.dueDate!.difference(sub.createdAt!).inSeconds;
    if (total <= 0) return 1.0;
    final elapsed = DateTime.now().difference(sub.createdAt!).inSeconds;
    return (elapsed / total).clamp(0.0, 1.0);
  }

  Future<void> _addSubtask({int? parentId}) async {
    final title = _subtaskController.text.trim();
    if (title.isEmpty) return;

    final newSub = Subtask(
      taskId: widget.task.id,
      parentSubtaskId: parentId,
      title: title,
      assignee: _newSubtaskAssignee,
      createdAt: DateTime.now(),
      dueDate: _newSubtaskDueDate,
    );
    final savedSub = await _db.insertSubtask(newSub);

    setState(() {
      _subtasks.add(savedSub);
      _subtaskController.clear();
      _newSubtaskAssignee = '';
      _newSubtaskDueDate = null;
    });

    final data = {
      'task_id': widget.task.id,
      'parent_subtask_id': parentId,
      'title': title,
      'is_completed': false,
      'assignee': savedSub.assignee,
      'created_at': savedSub.createdAt?.toIso8601String(),
      'due_date': savedSub.dueDate?.toIso8601String(),
      'user_id': AuthService.instance.userId!,
    };

    if (SyncService.instance.isOnline) {
      try { 
        await Supabase.instance.client.from('subtasks').insert(data); 
        debugPrint('Подзадача 1 уровня успешно отправлена: $data');
      } catch (e) { 
        debugPrint('ОШИБКА отправки подзадачи 1 уровня: $e'); 
        await _db.addToSyncQueue('subtasks', 'insert', data, '', ''); 
      }
    } else {
      await _db.addToSyncQueue('subtasks', 'insert', data, '', '');
    }
  }

  void _showAddSubtaskForParentDialog(Subtask parent) {
    final controller = TextEditingController();
    String selectedAssignee = '';
    DateTime? selectedDate;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setStateDialog) => AlertDialog(
          title: Text('Вложенная подзадача для "${parent.title}"'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: controller, decoration: const InputDecoration(labelText: 'Название')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: selectedAssignee.isEmpty ? null : selectedAssignee,
                decoration: const InputDecoration(labelText: 'Ответственный'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('Не назначен', style: TextStyle(color: Colors.grey))),
                  ..._employees.map((e) => DropdownMenuItem(value: e.name, child: Text(e.name))),
                ],
                onChanged: (val) => setStateDialog(() => selectedAssignee = val ?? ''),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                icon: const Icon(Icons.calendar_today),
                label: Text(selectedDate == null ? 'Выбрать дедлайн' : 'Дедлайн: ${DateFormat('dd.MM.yyyy').format(selectedDate!)}'),
                onPressed: () async {
                  final picked = await showDatePicker(context: context, initialDate: DateTime.now(), firstDate: DateTime.now(), lastDate: DateTime(2030));
                  if (picked != null) setStateDialog(() => selectedDate = picked);
                },
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
            ElevatedButton(
              onPressed: () async {
                final title = controller.text.trim();
                if (title.isEmpty) return;
                Navigator.pop(context);
                await _addSubtaskForParent(parent, title, selectedAssignee, selectedDate);
              },
              child: const Text('Добавить'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addSubtaskForParent(Subtask parent, String title, String assignee, DateTime? dueDate) async {
    final newSub = Subtask(
      taskId: widget.task.id,
      parentSubtaskId: parent.id,
      title: title,
      assignee: assignee,
      createdAt: DateTime.now(),
      dueDate: dueDate,
    );
    final savedSub = await _db.insertSubtask(newSub);

    setState(() {
      _subtasks.add(savedSub);
    });

    final data = {
      'task_id': widget.task.id,
      'parent_subtask_id': parent.id,
      'title': title,
      'is_completed': false,
      'assignee': assignee,
      'created_at': savedSub.createdAt?.toIso8601String(),
      'due_date': dueDate?.toIso8601String(),
      'user_id': AuthService.instance.userId!,
    };

    if (SyncService.instance.isOnline) {
      try { 
        await Supabase.instance.client.from('subtasks').insert(data); 
        debugPrint('Подзадача 2+ уровня успешно отправлена: $data');
      } catch (e) { 
        debugPrint('ОШИБКА отправки подзадачи 2+ уровня: $e'); 
        await _db.addToSyncQueue('subtasks', 'insert', data, '', ''); 
      }
    } else {
      await _db.addToSyncQueue('subtasks', 'insert', data, '', '');
    }
  }

  void _showEditSubtaskDialog(Subtask sub) {
    final titleController = TextEditingController(text: sub.title);
    String selectedAssignee = sub.assignee;
    DateTime? selectedDate = sub.dueDate;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setStateDialog) => AlertDialog(
          title: const Text('Редактировать подзадачу'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: titleController, decoration: const InputDecoration(labelText: 'Название')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: selectedAssignee.isEmpty ? null : selectedAssignee,
                decoration: const InputDecoration(labelText: 'Ответственный'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('Не назначен', style: TextStyle(color: Colors.grey))),
                  ..._employees.map((e) => DropdownMenuItem(value: e.name, child: Text(e.name))),
                ],
                onChanged: (val) => setStateDialog(() => selectedAssignee = val ?? ''),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                icon: const Icon(Icons.calendar_today),
                label: Text(selectedDate == null ? 'Выбрать дедлайн' : 'Дедлайн: ${DateFormat('dd.MM.yyyy').format(selectedDate!)}'),
                onPressed: () async {
                  final picked = await showDatePicker(context: context, initialDate: DateTime.now(), firstDate: DateTime.now(), lastDate: DateTime(2030));
                  if (picked != null) setStateDialog(() => selectedDate = picked);
                },
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
            ElevatedButton(
              onPressed: () async {
                final newTitle = titleController.text.trim();
                if (newTitle.isEmpty) return;
                Navigator.pop(context);
                final updated = sub.copyWith(title: newTitle, assignee: selectedAssignee, dueDate: selectedDate);
                await _db.updateSubtask(updated);
                final data = {'title': updated.title, 'assignee': updated.assignee, 'due_date': updated.dueDate?.toIso8601String()};
                if (SyncService.instance.isOnline) {
                  try { await Supabase.instance.client.from('subtasks').update(data).eq('id', sub.id!); } catch (e) { debugPrint('$e'); }
                } else {
                  await _db.addToSyncQueue('subtasks', 'update', data, 'id', sub.id.toString());
                }
                _loadData();
              },
              child: const Text('Сохранить'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleSubtask(Subtask subtask) async {
    final updated = subtask.copyWith(isCompleted: !subtask.isCompleted);
    await _db.updateSubtask(updated);
    if (mounted) setState(() { final index = _subtasks.indexWhere((s) => s.id == subtask.id); if (index != -1) _subtasks[index] = updated; });
    final data = {'is_completed': updated.isCompleted};
    if (SyncService.instance.isOnline) {
      try { await Supabase.instance.client.from('subtasks').update(data).eq('id', subtask.id!); } catch (e) {}
    } else {
      await _db.addToSyncQueue('subtasks', 'update', data, 'id', subtask.id.toString());
    }
  }

  Future<void> _deleteSubtask(Subtask subtask) async {
    await _db.deleteSubtask(subtask.id!);
    setState(() => _subtasks.removeWhere((s) => s.id == subtask.id));
    if (SyncService.instance.isOnline) {
      try { await Supabase.instance.client.from('subtasks').delete().eq('id', subtask.id!); } catch (e) {}
    } else {
      await _db.addToSyncQueue('subtasks', 'delete', {}, 'id', subtask.id.toString());
    }
  }

  void _showFilesDialog(Subtask sub) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Файлы отчета: ${sub.title}'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: sub.reportFiles.length,
            itemBuilder: (context, index) {
              final url = sub.reportFiles[index];
              String fileName = 'Файл ${index + 1}';
              try { fileName = Uri.parse(url).pathSegments.last; } catch (e) {}
              return ListTile(
                leading: const Icon(Icons.insert_drive_file, color: Colors.blue),
                title: Text(fileName, overflow: TextOverflow.ellipsis),
                subtitle: const Text('Нажмите, чтобы открыть', style: TextStyle(fontSize: 11)),
                onTap: () async {
                  final uri = Uri.parse(url);
                  if (await canLaunchUrl(uri)) await launchUrl(uri, mode: LaunchMode.externalApplication);
                },
              );
            },
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Закрыть'))],
      ),
    );
  }

  void _showReportDialog(Subtask subtask) {
    final textController = TextEditingController(text: subtask.reportText);
    List<PlatformFile> pickedFiles = [];
    bool isUploading = false;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setStateDialog) {
          return AlertDialog(
            title: Text('Отчет: ${subtask.title}'),
            content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(controller: textController, decoration: const InputDecoration(labelText: 'Что сделано?', border: OutlineInputBorder()), maxLines: 3),
                const SizedBox(height: 12),
                if (subtask.reportFiles.isNotEmpty) Align(alignment: Alignment.centerLeft, child: Text('Прикреплено файлов: ${subtask.reportFiles.length}', style: const TextStyle(color: Colors.green))),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  icon: const Icon(Icons.attach_file),
                  label: Text(pickedFiles.isEmpty ? 'Выбрать файлы' : 'Выбрано: ${pickedFiles.length}'),
                  onPressed: isUploading ? null : () async {
                    final result = await FilePicker.platform.pickFiles(allowMultiple: true);
                    if (result != null) setStateDialog(() => pickedFiles = result.files);
                  },
                ),
              ]),
            ),
            actions: [
              TextButton(onPressed: isUploading ? null : () => Navigator.pop(context), child: const Text('Отмена')),
              ElevatedButton(
                onPressed: isUploading ? null : () async {
                  setStateDialog(() => isUploading = true);
                  List<String> finalUrls = List.from(subtask.reportFiles);
                  if (pickedFiles.isNotEmpty && SyncService.instance.isOnline) {
                    for (var file in pickedFiles) {
                      try {
                        final path = file.path; if (path == null) continue;
                        final ext = file.name.split('.').last;
                        final fileName = '${DateTime.now().millisecondsSinceEpoch}.$ext';
                        final storagePath = '${AuthService.instance.userId!}/${subtask.id}/$fileName';
                        await Supabase.instance.client.storage.from('reports').upload(storagePath, File(path)).timeout(const Duration(seconds: 10));
                        finalUrls.add(Supabase.instance.client.storage.from('reports').getPublicUrl(storagePath));
                      } catch (e) { debugPrint('$e'); if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка загрузки: $e'), backgroundColor: Colors.red)); }
                    }
                  }
                  final updated = subtask.copyWith(reportText: textController.text.trim(), reportFiles: finalUrls, reportCreatedAt: DateTime.now());
                  await _db.updateSubtask(updated);
                  final data = {'report_text': updated.reportText, 'report_files': updated.reportFiles, 'report_created_at': updated.reportCreatedAt?.toIso8601String()};
                  if (SyncService.instance.isOnline) {
                    try { await Supabase.instance.client.from('subtasks').update(data).eq('id', subtask.id!); } catch (e) { await _db.addToSyncQueue('subtasks', 'update', data, 'id', subtask.id.toString()); }
                  } else {
                    await _db.addToSyncQueue('subtasks', 'update', data, 'id', subtask.id.toString());
                  }
                  _loadData();
                  if (mounted) Navigator.pop(context);
                },
                child: isUploading ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Сохранить'),
              ),
            ],
          );
        }
      ),
    );
  }

  Widget _buildSubtaskCard(Subtask sub, {bool isNested = false, int level = 1}) {
    bool isOverdue = sub.dueDate != null && sub.dueDate!.isBefore(DateTime.now()) && !sub.isCompleted;
    double progress = _calculateProgress(sub);

    // Вычисляем отступ в зависимости от уровня вложенности
    final double leftMargin = 48.0 * (level - 1);

    return Card(
      margin: EdgeInsets.only(left: leftMargin, right: 0, top: 4, bottom: 4),
      elevation: isNested ? 0 : 1,
      color: isNested ? Colors.grey.shade100 : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: isNested ? BorderSide(color: Colors.grey.shade400, width: 1) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: sub.isCompleted
                ? Container(color: Colors.green.shade100.withOpacity(0.5))
                : FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: progress,
                    child: Container(color: isOverdue ? Colors.red.shade200.withOpacity(0.6) : Colors.red.shade100.withOpacity(0.4)),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 8.0),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Column(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(height: 24, child: Checkbox(value: sub.isCompleted, onChanged: (_) => _toggleSubtask(sub), materialTapTargetSize: MaterialTapTargetSize.shrinkWrap)),
                Text(sub.createdAt != null ? DateFormat('dd.MM.yyyy').format(sub.createdAt!) : '--.--.----', style: const TextStyle(fontSize: 9, color: Colors.grey)),
              ]),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(sub.title, style: TextStyle(fontSize: 15, decoration: sub.isCompleted ? TextDecoration.lineThrough : null, color: sub.isCompleted ? Colors.grey : Colors.black87)),
                  const SizedBox(height: 2),
                  if (sub.assignee.isNotEmpty) Text(sub.assignee, style: const TextStyle(fontSize: 11, color: Colors.indigo)),
                  if (sub.reportCreatedAt != null || sub.reportText.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2.0),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        if (sub.reportCreatedAt != null) Text(DateFormat('dd.MM.yyyy').format(sub.reportCreatedAt!), style: const TextStyle(fontSize: 11, color: Colors.green, fontWeight: FontWeight.bold)),
                        if (sub.reportCreatedAt != null && sub.reportText.isNotEmpty) const SizedBox(width: 8),
                        if (sub.reportText.isNotEmpty) Expanded(child: Text(sub.reportText, style: const TextStyle(fontSize: 12, color: Colors.green))),
                      ]),
                    ),
                  if (sub.reportFiles.isNotEmpty)
                    InkWell(
                      onTap: () => _showFilesDialog(sub),
                      child: Text('📎 Файлов: ${sub.reportFiles.length} (посмотреть)', style: const TextStyle(fontSize: 11, color: Colors.blue, decoration: TextDecoration.underline)),
                    ),
                ]),
              ),
              Column(mainAxisSize: MainAxisSize.min, children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(icon: const Icon(Icons.add_circle_outline, color: Colors.green, size: 20), tooltip: 'Добавить вложенную подзадачу', onPressed: () => _showAddSubtaskForParentDialog(sub)),
                  IconButton(icon: const Icon(Icons.edit, color: Colors.blueGrey, size: 20), tooltip: 'Редактировать подзадачу', onPressed: () => _showEditSubtaskDialog(sub)),
                  IconButton(icon: const Icon(Icons.note_add, color: Colors.orange, size: 20), tooltip: 'Добавить отчет', onPressed: () => _showReportDialog(sub)),
                  IconButton(icon: const Icon(Icons.delete, color: Colors.red, size: 20), tooltip: 'Удалить', onPressed: () => _deleteSubtask(sub)),
                ]),
                Text(
                  sub.dueDate != null ? DateFormat('dd.MM.yyyy').format(sub.dueDate!) : '--.--.----',
                  style: TextStyle(fontSize: 9, color: isOverdue ? Colors.red : Colors.grey, fontWeight: isOverdue ? FontWeight.bold : FontWeight.normal),
                ),
              ]),
            ]),
          ),
        ],
      ),
    );
  }

  // Рекурсивная функция для построения дерева подзадач
  List<Widget> _buildSubtaskTree(List<Subtask> allSubtasks, int? parentId, int level) {
    final children = allSubtasks.where((s) => s.parentSubtaskId == parentId).toList();
    List<Widget> widgets = [];
    for (var sub in children) {
      widgets.add(_buildSubtaskCard(sub, isNested: parentId != null, level: level));
      widgets.addAll(_buildSubtaskTree(allSubtasks, sub.id, level + 1));
    }
    return widgets;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.task.title), backgroundColor: Theme.of(context).colorScheme.inversePrimary),
      body: Column(
        children: [
          Container(
            width: double.infinity, padding: const EdgeInsets.all(16), color: Colors.grey.shade100,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (widget.task.category.isNotEmpty) Text('Категория: ${widget.task.category}'),
              if (widget.task.assignee.isNotEmpty) Text('Ответственный: ${widget.task.assignee}'),
              if (widget.task.dueDate != null) Text('Дедлайн: ${DateFormat('dd/MM/yyyy').format(widget.task.dueDate!)}'),
            ]),
          ),
          const Padding(padding: EdgeInsets.all(16.0), child: Text('Подзадачи (Чек-лист)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Column(children: [
              Row(children: [
                Expanded(child: TextField(controller: _subtaskController, decoration: const InputDecoration(hintText: 'Что нужно сделать?', isDense: true), onSubmitted: (_) => _addSubtask())),
                IconButton(icon: const Icon(Icons.add_circle, color: Colors.indigo, size: 30), onPressed: () => _addSubtask()),
              ]),
              Row(children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _newSubtaskAssignee.isEmpty ? null : _newSubtaskAssignee,
                    decoration: const InputDecoration(labelText: 'Ответственный', isDense: true),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('Не назначен', style: TextStyle(color: Colors.grey))),
                      ..._employees.map((e) => DropdownMenuItem(value: e.name, child: Text(e.name))),
                    ],
                    onChanged: (val) => setState(() => _newSubtaskAssignee = val ?? ''),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  icon: const Icon(Icons.calendar_today, size: 18),
                  label: Text(_newSubtaskDueDate == null ? 'Дедлайн' : DateFormat('dd.MM.yyyy').format(_newSubtaskDueDate!)),
                  onPressed: () async {
                    final picked = await showDatePicker(context: context, initialDate: DateTime.now(), firstDate: DateTime.now(), lastDate: DateTime(2030));
                    if (picked != null) setState(() => _newSubtaskDueDate = picked);
                  },
                ),
              ]),
            ]),
          ),
          const Divider(),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _subtasks.isEmpty
                    ? const Center(child: Text('Нет подзадач. Добавьте первую!', style: TextStyle(color: Colors.grey)))
                    : ListView(
                        children: _buildSubtaskTree(_subtasks, null, 1),
                      ),
          ),
        ],
      ),
    );
  }
}