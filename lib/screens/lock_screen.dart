import 'package:flutter/material.dart';
import 'package:pattern_lock/pattern_lock.dart';
import '../services/lock_service.dart';
import 'main_screen.dart';

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  LockMethod _method = LockMethod.none;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final method = await LockService.instance.getMethod();
    setState(() {
      _method = method;
      _isLoading = false;
    });
    if (method == LockMethod.biometric) _tryBiometric();
  }

  Future<void> _tryBiometric() async {
    final ok = await LockService.instance.checkBiometric();
    if (ok && mounted) {
      LockService.markUnlocked();
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const MainScreen()));
    }
  }

  void _onPatternCompleted(List<int> pattern) async {
    final saved = await LockService.instance.getPattern();
    if (saved != null && _listEquals(saved, pattern)) {
      LockService.markUnlocked();
      if (mounted) {
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const MainScreen()));
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Неверный графический ключ'), backgroundColor: Colors.red),
        );
      }
    }
  }

  bool _listEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    return Scaffold(
      appBar: AppBar(title: const Text('Вход в приложение'), centerTitle: true),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_outline, size: 64, color: Colors.indigo),
            const SizedBox(height: 24),
            Text(
              _method == LockMethod.biometric ? 'Приложите палец / посмотрите в камеру' : 'Введите графический ключ',
              style: const TextStyle(fontSize: 16),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            if (_method == LockMethod.biometric)
              ElevatedButton.icon(
                icon: const Icon(Icons.fingerprint, size: 32),
                label: const Text('Разблокировать'),
                onPressed: _tryBiometric,
                style: ElevatedButton.styleFrom(padding: const EdgeInsets.all(20)),
              )
            else if (_method == LockMethod.pattern)
              SizedBox(
                width: 300,
                height: 300,
                child: PatternLock(
                  selectedColor: Colors.indigo,
                  showInput: true,
                  onInputComplete: _onPatternCompleted,
                ),
              ),
          ],
        ),
      ),
    );
  }
}