class Employee {
  final int? id;
  final String name;
  final String position; // Должность
  final int? departmentId;
  final String departmentName; // Для удобного отображения

  Employee({
    this.id,
    required this.name,
    this.position = '',
    this.departmentId,
    this.departmentName = '',
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'position': position,
    'department_id': departmentId,
  };

  factory Employee.fromMap(Map<String, dynamic> map) => Employee(
    id: map['id'] as int?,
    name: map['name'] as String,
    position: map['position'] as String? ?? '',
    departmentId: map['department_id'] as int?,
  );
}