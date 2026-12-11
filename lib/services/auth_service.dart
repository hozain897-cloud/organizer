import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthService {
  static final AuthService instance = AuthService._();
  AuthService._();

  final ValueNotifier<bool> isLoggedInNotifier = ValueNotifier<bool>(false);
  bool get isLoggedIn => isLoggedInNotifier.value;

  String? _cachedUserId;
  String? get userId => Supabase.instance.client.auth.currentUser?.id ?? _cachedUserId;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _cachedUserId = prefs.getString('cached_user_id');
    
    // Проверяем сессию Supabase ИЛИ локальный кэш
    final hasSession = Supabase.instance.client.auth.currentSession != null;
    isLoggedInNotifier.value = hasSession || _cachedUserId != null;
  }

  Future<void> saveSession(String userId, String email, String password) async {
    _cachedUserId = userId;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('cached_user_id', userId);
    await prefs.setString('cached_email', email);
    await prefs.setString('cached_password_hash', _hash(password));
    isLoggedInNotifier.value = true;
  }

  Future<bool> tryOfflineLogin(String email, String password) async {
    final prefs = await SharedPreferences.getInstance();
    final cachedEmail = prefs.getString('cached_email');
    final cachedHash = prefs.getString('cached_password_hash');
    final cachedUserId = prefs.getString('cached_user_id');

    if (cachedEmail == email && cachedHash == _hash(password) && cachedUserId != null) {
      _cachedUserId = cachedUserId;
      isLoggedInNotifier.value = true;
      return true;
    }
    return false;
  }

  Future<void> clearSession() async {
    _cachedUserId = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('cached_user_id');
    await prefs.remove('cached_email');
    await prefs.remove('cached_password_hash');
    isLoggedInNotifier.value = false;
  }

  String _hash(String input) {
    return sha256.convert(utf8.encode(input)).toString();
  }
}