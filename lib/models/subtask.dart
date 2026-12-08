import 'dart:convert';

class Subtask {
  final int? id;
  final int? taskId;
  final int? parentSubtaskId; // NEW
  final String title;
  final bool isCompleted;
  final String assignee;
  final String reportText;
  final List<String> reportFiles;
  final DateTime? createdAt;
  final DateTime? reportCreatedAt;
  final DateTime? dueDate;

  Subtask({
    this.id,
    this.taskId,
    this.parentSubtaskId,
    required this.title,
    this.isCompleted = false,
    this.assignee = '',
    this.reportText = '',
    this.reportFiles = const [],
    this.createdAt,
    this.reportCreatedAt,
    this.dueDate,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'task_id': taskId,
      'parent_subtask_id': parentSubtaskId,
      'title': title,
      'is_completed': isCompleted ? 1 : 0,
      'assignee': assignee,
      'report_text': reportText,
      'report_files': jsonEncode(reportFiles),
      'created_at': createdAt?.toIso8601String(),
      'report_created_at': reportCreatedAt?.toIso8601String(),
      'due_date': dueDate?.toIso8601String(),
    };
  }

  factory Subtask.fromMap(Map<String, dynamic> map) {
    List<String> files = [];
    try {
      final decoded = jsonDecode(map['report_files'] as String? ?? '[]');
      if (decoded is List) files = decoded.cast<String>();
    } catch (e) {}

    return Subtask(
      id: map['id'] as int?,
      taskId: map['task_id'] as int?,
      parentSubtaskId: map['parent_subtask_id'] as int?,
      title: map['title'] as String,
      isCompleted: (map['is_completed'] as int) == 1,
      assignee: map['assignee'] as String? ?? '',
      reportText: map['report_text'] as String? ?? '',
      reportFiles: files,
      createdAt: map['created_at'] != null ? DateTime.parse(map['created_at'] as String) : null,
      reportCreatedAt: map['report_created_at'] != null ? DateTime.parse(map['report_created_at'] as String) : null,
      dueDate: map['due_date'] != null ? DateTime.parse(map['due_date'] as String) : null,
    );
  }

  Subtask copyWith({
    int? id,
    int? taskId,
    int? parentSubtaskId,
    String? title,
    bool? isCompleted,
    String? assignee,
    String? reportText,
    List<String>? reportFiles,
    DateTime? createdAt,
    DateTime? reportCreatedAt,
    DateTime? dueDate,
  }) {
    return Subtask(
      id: id ?? this.id,
      taskId: taskId ?? this.taskId,
      parentSubtaskId: parentSubtaskId ?? this.parentSubtaskId,
      title: title ?? this.title,
      isCompleted: isCompleted ?? this.isCompleted,
      assignee: assignee ?? this.assignee,
      reportText: reportText ?? this.reportText,
      reportFiles: reportFiles ?? this.reportFiles,
      createdAt: createdAt ?? this.createdAt,
      reportCreatedAt: reportCreatedAt ?? this.reportCreatedAt,
      dueDate: dueDate ?? this.dueDate,
    );
  }
}