class Department {
  final int? id;
  final String name;

  Department({this.id, required this.name});

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
    };
  }

  factory Department.fromMap(Map<String, dynamic> map) {
    return Department(
      id: map['id'] as int?,
      name: map['name'] as String,
    );
  }

  // Метод для создания копии с измененным названием
  Department copyWith({int? id, String? name}) {
    return Department(
      id: id ?? this.id,
      name: name ?? this.name,
    );
  }
}