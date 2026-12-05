import 'dart:io';
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum LockMethod { none, biometric, pattern }

class LockService {
  static final LockService instance = LockService._();
  LockService._();

  final LocalAuthentication _auth = LocalAuthentication();
  static bool _unlockedThisSession = false;

  static bool get isUnlocked => _unlockedThisSession;
  static void markUnlocked() => _unlockedThisSession = true;
  static void resetUnlocked() => _unlockedThisSession = false;

  /// Биометрия доступна только на Android (и iOS, если понадобится)
  bool get isBiometricSupportedPlatform => Platform.isAndroid || Platform.isIOS;

  Future<LockMethod> getMethod() async {
    final prefs = await SharedPreferences.getInstance();
    final s = prefs.getString('lock_method') ?? 'none';
    return LockMethod.values.firstWhere((e) => e.name == s, orElse: () => LockMethod.none);
  }

  Future<void> setMethod(LockMethod method) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('lock_method', method.name);
    if (method == LockMethod.none) markUnlocked();
  }

  Future<List<int>?> getPattern() async {
    final prefs = await SharedPreferences.getInstance();
    final s = prefs.getString('lock_pattern');
    if (s == null || s.isEmpty) return null;
    return s.split(',').map((e) => int.parse(e)).toList();
  }

  Future<void> setPattern(List<int> pattern) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('lock_pattern', pattern.join(','));
  }

  Future<void> clearPattern() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('lock_pattern');
  }

  /// Проверка биометрии. На Windows всегда false.
  Future<bool> checkBiometric() async {
    if (!isBiometricSupportedPlatform) return false;
    try {
      final canCheck = await _auth.canCheckBiometrics || await _auth.isDeviceSupported();
      if (!canCheck) return false;
      return await _auth.authenticate(
        localizedReason: 'Подтвердите вход в Органайзер',
        options: const AuthenticationOptions(biometricOnly: false, stickyAuth: true),
      );
    } catch (e) {
      debugPrint('Ошибка биометрии: $e');
      return false;
    }
  }

  /// Доступна ли биометрия на устройстве. На Windows всегда false.
  Future<bool> canUseBiometric() async {
    if (!isBiometricSupportedPlatform) return false;
    try {
      return await _auth.canCheckBiometrics || await _auth.isDeviceSupported();
    } catch (e) {
      return false;
    }
  }
}