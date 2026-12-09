import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';

/// Menyimpan dan mengelola pengaturan aplikasi.
class SettingsStore extends ChangeNotifier {
  static const _key = 'codeagent_settings_v1';

  AppSettings s = AppSettings();
  SharedPreferences? _prefs;

  Future<void> load() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      final raw = _prefs!.getString(_key);
      if (raw != null && raw.isNotEmpty) {
        s = AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      }
    } catch (e) {
      debugPrint('Gagal memuat pengaturan: $e');
      s = AppSettings();
    }
    notifyListeners();
  }

  Future<void> save() async {
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs!.setString(_key, jsonEncode(s.toJson()));
    } catch (e) {
      debugPrint('Gagal menyimpan pengaturan: $e');
    }
    notifyListeners();
  }

  /// Tambah entri log error (maks 30, terbaru di depan).
  void addLog(String message) {
    final now = DateTime.now();
    final stamp =
        '${now.year}-${_two(now.month)}-${_two(now.day)} ${_two(now.hour)}:${_two(now.minute)}:${_two(now.second)}';
    s.logs.insert(0, LogEntry(time: stamp, message: message));
    if (s.logs.length > 30) {
      s.logs = s.logs.sublist(0, 30);
    }
  }

  static String _two(int n) => n.toString().padLeft(2, '0');
}
