import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../database/db_helper.dart';
import '../models/note.dart';
import '../services/sync_service.dart';

class NoteListScreen extends StatefulWidget {
  const NoteListScreen({super.key});

  @override
  State<NoteListScreen> createState() => _NoteListScreenState();
}

class _NoteListScreenState extends State<NoteListScreen> {
  final DbHelper _db = DbHelper.instance;
  List<Note> _notes = [];
  bool _isLoading = true;

  StreamSubscription<SyncEvent>? _syncSub;

  @override
  void initState() {
    super.initState();
    _loadNotes();

    _syncSub = SyncService.instance.dataChanged.listen((event) {
      if (event.table == SyncTable.notes) {
        _loadNotes();
      }
    });
  }

  @override
  void dispose() {
    _syncSub?.cancel();
    super.dispose();
  }

  Future<void> _loadNotes() async {
    if (mounted) setState(() => _isLoading = true);
    final notes = await _db.getAllNotes();
    if (mounted) setState(() {
      _notes = notes;
      _isLoading = false;
    });
  }

  Future<void> _addNote(String title, String content) async {
    if (title.trim().isEmpty && content.trim().isEmpty) return;
    final newNote = Note(
      title: title.trim().isEmpty ? 'Без названия' : title.trim(),
      content: content.trim(),
      createdAt: DateTime.now(),
    );
    final savedNote = await _db.insertNote(newNote);

    setState(() {
      _notes.insert(0, savedNote);
    });

    final data = {
      'title': savedNote.title,
      'content': savedNote.content,
      'created_at': savedNote.createdAt.toIso8601String(),
      'user_id': Supabase.instance.client.auth.currentUser!.id,
    };

    if (SyncService.instance.isOnline) {
      try {
        await Supabase.instance.client.from('notes').insert(data);
      } catch (e) {
        debugPrint('$e');
        await _db.addToSyncQueue('notes', 'insert', data, '', '');
      }
    } else {
      await _db.addToSyncQueue('notes', 'insert', data, '', '');
    }
  }

  Future<void> _deleteNote(Note note) async {
    if (note.id == null) return;
    await _db.deleteNote(note.id!);
    setState(() => _notes.removeWhere((n) => n.id == note.id));

    if (SyncService.instance.isOnline) {
      try { await Supabase.instance.client.from('notes').delete().eq('id', note.id!); } catch (e) {}
    } else {
      await _db.addToSyncQueue('notes', 'delete', {}, 'id', note.id.toString());
    }
  }

  void _showAddNoteDialog() {
    final titleController = TextEditingController();
    final contentController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Новая заметка'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                decoration: const InputDecoration(labelText: 'Заголовок'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: contentController,
                decoration: const InputDecoration(labelText: 'Текст заметки'),
                maxLines: 5,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
          ElevatedButton(
            onPressed: () {
              _addNote(titleController.text, contentController.text);
              Navigator.pop(context);
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
  }

  void _viewNote(Note note) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(note.title),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Создано: ${DateFormat('dd.MM.yyyy HH:mm').format(note.createdAt)}',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const Divider(),
              const SizedBox(height: 8),
              Text(note.content, style: const TextStyle(fontSize: 16)),
            ],
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Закрыть'))],
      ),
    );
  }

  Future<void> _manualSync() async {
    if (!SyncService.instance.isOnline) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Нет интернета')));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Синхронизация заметок...')));
    await SyncService.instance.pullNotes();
    await _loadNotes();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Заметок в облаке: ${_notes.length}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Мои заметки'),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          IconButton(icon: const Icon(Icons.cloud_sync), tooltip: 'Синхронизировать', onPressed: _manualSync),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _notes.isEmpty
              ? const Center(child: Text('Пока нет заметок.\nНажмите + чтобы создать.', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: Colors.grey)))
              : ListView.builder(
                  itemCount: _notes.length,
                  itemBuilder: (context, index) {
                    final note = _notes[index];
                    return Dismissible(
                      key: ValueKey(note.id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        color: Colors.red,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        child: const Icon(Icons.delete, color: Colors.white),
                      ),
                      onDismissed: (_) => _deleteNote(note),
                      child: Card(
                        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        child: ListTile(
                          leading: const Icon(Icons.note, color: Colors.indigo),
                          title: Text(note.title, style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text(
                            note.content.length > 50
                                ? '${note.content.substring(0, 50)}...'
                                : note.content,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => _viewNote(note),
                        ),
                      ),
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddNoteDialog,
        child: const Icon(Icons.add),
      ),
    );
  }
}