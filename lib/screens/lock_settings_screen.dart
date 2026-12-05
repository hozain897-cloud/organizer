import 'package:flutter/material.dart';
import 'package:pattern_lock/pattern_lock.dart';
import '../services/lock_service.dart';

class LockSettingsScreen extends StatefulWidget {
  const LockSettingsScreen({super.key});

  @override
  State<LockSettingsScreen> createState() => _LockSettingsScreenState();
}

class _LockSettingsScreenState extends State<LockSettingsScreen> {
  LockMethod _currentMethod = LockMethod.none;
  bool _biometricAvailable = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final method = await LockService.instance.getMethod();
    final bio = await LockService.instance.canUseBiometric();
    if (mounted) {
      setState(() {
        _currentMethod = method;
        _biometricAvailable = bio;
      });
    }
  }

  Future<void> _selectMethod(LockMethod method) async {
    if (method == LockMethod.biometric) {
      if (!_biometricAvailable) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Биометрия недоступна на этом устройстве')),
        );
        return;
      }
      final ok = await LockService.instance.checkBiometric();
      if (!ok) return;
      await LockService.instance.setMethod(method);
      if (mounted) setState(() => _currentMethod = method);
    } else if (method == LockMethod.pattern) {
      _showSetPatternDialog();
    } else {
      await LockService.instance.setMethod(LockMethod.none);
      await LockService.instance.clearPattern();
      if (mounted) setState(() => _currentMethod = LockMethod.none);
    }
  }

  void _showSetPatternDialog() {
    List<int>? firstPattern;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Нарисуйте ключ'),
          content: SizedBox(
            width: 280,
            height: 280,
            child: PatternLock(
              selectedColor: Colors.indigo,
              showInput: true,
              onInputComplete: (pattern) async {
                if (firstPattern == null) {
                  if (pattern.length < 4) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Соедините минимум 4 точки')),
                      );
                    }
                    return;
                  }
                  firstPattern = pattern;
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Повторите ключ для подтверждения')),
                    );
                  }
                } else {
                  if (pattern.join(',') == firstPattern!.join(',')) {
                    await LockService.instance.setPattern(pattern);
                    await LockService.instance.setMethod(LockMethod.pattern);
                    if (mounted) {
                      Navigator.pop(dialogContext);
                      setState(() => _currentMethod = LockMethod.pattern);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Графический ключ установлен')),
                      );
                    }
                  } else {
                    firstPattern = null;
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Ключи не совпадают. Попробуйте снова')),
                      );
                    }
                  }
                }
              },
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Отмена')),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Защита приложения'), centerTitle: true),
      body: ListView(
        children: [
          const Padding(
            padding: EdgeInsets.all(16.0),
            child: Text('Способ входа в приложение', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ),
          RadioListTile<LockMethod>(
            value: LockMethod.none,
            groupValue: _currentMethod,
            onChanged: (_) => _selectMethod(LockMethod.none),
            title: const Text('Без паролей'),
            subtitle: const Text('Приложение помнит вас и открывается сразу'),
            secondary: const Icon(Icons.lock_open, color: Colors.green),
          ),
          RadioListTile<LockMethod>(
            value: LockMethod.biometric,
            groupValue: _currentMethod,
            onChanged: (_) => _selectMethod(LockMethod.biometric),
            title: const Text('Биометрия'),
            subtitle: Text(_biometricAvailable ? 'Отпечаток пальца / Face ID / Windows Hello' : 'Недоступно на этом устройстве'),
            secondary: Icon(Icons.fingerprint, color: _biometricAvailable ? Colors.blue : Colors.grey),
          ),
          RadioListTile<LockMethod>(
            value: LockMethod.pattern,
            groupValue: _currentMethod,
            onChanged: (_) => _selectMethod(LockMethod.pattern),
            title: const Text('Графический ключ'),
            subtitle: const Text('Нарисуйте узор из точек'),
            secondary: const Icon(Icons.gesture, color: Colors.orange),
          ),
        ],
      ),
    );
  }
}