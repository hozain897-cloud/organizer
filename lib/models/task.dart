class Task {
  final int? id;
  final String title;
  final bool isCompleted;
  final DateTime? dueDate;
  final String category; // Теперь может быть пустой
  final int status;

  Task({
    this.id,
    required this.title,
    this.isCompleted = false,
    this.dueDate,
    this.category = '', // <-- По умолчанию пусто
    this.status = 0,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'isCompleted': isCompleted ? 1 : 0,
      'dueDate': dueDate?.toIso8601String(),
      'category': category,
      'status': status,
    };
  }

  factory Task.fromMap(Map<String, dynamic> map) {
    return Task(
      id: map['id'] as int?,
      title: map['title'] as String,
      isCompleted: (map['isCompleted'] as int) == 1,
      dueDate: map['dueDate'] != null ? DateTime.parse(map['dueDate'] as String) : null,
      category: map['category'] as String? ?? '', // <-- Если null, то пусто
      status: map['status'] as int? ?? 0,
    );
  }

  Task copyWith({
    int? id,
    String? title,
    bool? isCompleted,
    DateTime? dueDate,
    String? category,
    int? status,
  }) {
    return Task(
      id: id ?? this.id,
      title: title ?? this.title,
      isCompleted: isCompleted ?? this.isCompleted,
      dueDate: dueDate ?? this.dueDate,
      category: category ?? this.category,
      status: status ?? this.status,
    );
  }
}