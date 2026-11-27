import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/task.dart';

class KanbanBoard extends StatelessWidget {
  final List<Task> tasks;
  final Function(Task) onStatusChange;

  const KanbanBoard({
    super.key,
    required this.tasks,
    required this.onStatusChange,
  });

  @override
  Widget build(BuildContext context) {
    final todoTasks = tasks.where((t) => t.status == 0 && !t.isCompleted).toList();
    final inProgressTasks = tasks.where((t) => t.status == 1 && !t.isCompleted).toList();
    final doneTasks = tasks.where((t) => t.isCompleted || t.status == 2).toList();

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.all(8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildColumn(context, 'В плане', Colors.blue.shade50, todoTasks, 0),
          _buildColumn(context, 'В работе', Colors.orange.shade50, inProgressTasks, 1),
          _buildColumn(context, 'Готово', Colors.green.shade50, doneTasks, 2),
        ],
      ),
    );
  }

  Widget _buildColumn(BuildContext context, String title, Color bgColor, List<Task> columnTasks, int columnStatus) {
    return DragTarget<Task>(
      // Разрешаем принимать любые задачи
      onWillAcceptWithDetails: (details) => true,
      // Когда задачу отпустили в эту колонку
      onAcceptWithDetails: (details) {
        final droppedTask = details.data;
        // Меняем статус задачи, если он отличается от текущего статуса колонки
        if (droppedTask.status != columnStatus || droppedTask.isCompleted != (columnStatus == 2)) {
          onStatusChange(droppedTask.copyWith(
            status: columnStatus,
            isCompleted: columnStatus == 2,
          ));
        }
      },
      builder: (context, candidateData, rejectedData) {
        // Если над колонкой сейчас тащат карточку, подсвечиваем её
        final isHovering = candidateData.isNotEmpty;
        
        return Container(
          width: 280,
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            color: isHovering ? bgColor.withOpacity(0.8) : bgColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isHovering ? Colors.indigo.withOpacity(0.5) : Colors.transparent,
              width: 2,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.all(12.0),
                child: Text(
                  '$title (${columnTasks.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: columnTasks.length,
                  itemBuilder: (context, index) {
                    final task = columnTasks[index];
                    return _buildDraggableCard(context, task, columnStatus);
                  },
                ),
              ),
              if (columnTasks.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: Center(
                    child: Text('Пусто', style: TextStyle(color: Colors.grey)),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDraggableCard(BuildContext context, Task task, int currentStatus) {
    return Draggable<Task>(
      data: task,
      // То, что будет "лететь" за мышкой
      feedback: Material(
        elevation: 4,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 250, // Чуть уже, чем сама колонка, для красоты
          padding: const EdgeInsets.all(12.0),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(task.title, style: const TextStyle(fontWeight: FontWeight.w500)),
              const SizedBox(height: 8),
              Text('Категория: ${task.category}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ],
          ),
        ),
      ),
      // Что остается на месте карточки, пока мы её тащим (полупрозрачное)
      childWhenDragging: Opacity(
        opacity: 0.3,
        child: _buildCardContent(context, task, currentStatus),
      ),
      // Сама карточка
      child: _buildCardContent(context, task, currentStatus),
    );
  }

  Widget _buildCardContent(BuildContext context, Task task, int currentStatus) {
    final isOverdue = task.dueDate != null && task.dueDate!.isBefore(DateTime.now()) && !task.isCompleted;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: InkWell(
        // Оставим клик как альтернативу: 0 -> 1 -> 2 -> 0
        onTap: () {
          int newStatus = (currentStatus + 1) % 3;
          onStatusChange(task.copyWith(status: newStatus, isCompleted: newStatus == 2));
        },
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                task.title,
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  decoration: task.isCompleted ? TextDecoration.lineThrough : null,
                  color: task.isCompleted ? Colors.grey : null,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.folder, size: 14, color: Colors.grey.shade600),
                  const SizedBox(width: 4),
                  Text(
                    task.category,
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
              ),
              if (task.dueDate != null) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.calendar_today, size: 14, color: isOverdue ? Colors.red : Colors.grey.shade600),
                    const SizedBox(width: 4),
                    Text(
                      DateFormat('dd.MM.yyyy').format(task.dueDate!),
                      style: TextStyle(
                        fontSize: 12,
                        color: isOverdue ? Colors.red : Colors.grey.shade600,
                        fontWeight: isOverdue ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}