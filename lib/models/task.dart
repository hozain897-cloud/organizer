class Task {
  final int? id;
  final String title;
  final bool isCompleted;
  final DateTime? dueDate;
  final String category; // Новое поле: категория

  Task({
    this.id,
    required this.title,
    this.isCompleted = false,
    this.dueDate,
    this.category = 'Общее', // По умолчанию "Общее"
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'isCompleted': isCompleted ? 1 : 0,
      'dueDate': dueDate?.toIso8601String(),
      'category': category, // Сохраняем в БД
    };
  }

  factory Task.fromMap(Map<String, dynamic> map) {
    return Task(
      id: map['id'] as int?,
      title: map['title'] as String,
      isCompleted: (map['isCompleted'] as int) == 1,
      dueDate: map['dueDate'] != null 
          ? DateTime.parse(map['dueDate'] as String) 
          : null,
      category: map['category'] as String? ?? 'Общее', // Если null, ставим Общее
    );
  }

  Task copyWith({
    int? id, 
    String? title, 
    bool? isCompleted, 
    DateTime? dueDate,
    String? category, // Добавили сюда
  }) {
    return Task(
      id: id ?? this.id,
      title: title ?? this.title,
      isCompleted: isCompleted ?? this.isCompleted,
      dueDate: dueDate ?? this.dueDate,
      category: category ?? this.category,
    );
  }
}