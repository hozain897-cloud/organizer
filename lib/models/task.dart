class Task {
  final int? id;
  final String title;
  final bool isCompleted;
  final DateTime? dueDate;
  final String category;
  final int status;
  final String assignee;
  final bool isPlannerTask;
  final DateTime? createdAt; // <-- Новое поле

  Task({
    this.id,
    required this.title,
    this.isCompleted = false,
    this.dueDate,
    this.category = '',
    this.status = 0,
    this.assignee = '',
    this.isPlannerTask = false,
    this.createdAt, // <-- По умолчанию null, но при создании будем ставить DateTime.now()
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'isCompleted': isCompleted ? 1 : 0,
      'dueDate': dueDate?.toIso8601String(),
      'category': category,
      'status': status,
      'assignee': assignee,
      'isPlannerTask': isPlannerTask ? 1 : 0,
      'createdAt': createdAt?.toIso8601String(),
    };
  }

  factory Task.fromMap(Map<String, dynamic> map) {
    return Task(
      id: map['id'] as int?,
      title: map['title'] as String,
      isCompleted: (map['isCompleted'] as int) == 1,
      dueDate: map['dueDate'] != null ? DateTime.parse(map['dueDate'] as String) : null,
      category: map['category'] as String? ?? '',
      status: map['status'] as int? ?? 0,
      assignee: map['assignee'] as String? ?? '',
      isPlannerTask: (map['isPlannerTask'] as int?) == 1,
      createdAt: map['createdAt'] != null ? DateTime.parse(map['createdAt'] as String) : null,
    );
  }

  Task copyWith({
    int? id,
    String? title,
    bool? isCompleted,
    DateTime? dueDate,
    String? category,
    int? status,
    String? assignee,
    bool? isPlannerTask,
    DateTime? createdAt,
  }) {
    return Task(
      id: id ?? this.id,
      title: title ?? this.title,
      isCompleted: isCompleted ?? this.isCompleted,
      dueDate: dueDate ?? this.dueDate,
      category: category ?? this.category,
      status: status ?? this.status,
      assignee: assignee ?? this.assignee,
      isPlannerTask: isPlannerTask ?? this.isPlannerTask,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}