import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/models.dart';

/// Menyimpan sesi percakapan sebagai file JSON di penyimpanan aplikasi.
class SessionStore {
  Future<Directory> _dir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/sessions');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<void> save(Session session) async {
    try {
      final dir = await _dir();
      final file = File('${dir.path}/${session.id}.json');
      await file.writeAsString(jsonEncode(session.toJson()), flush: true);
    } catch (e) {
      debugPrint('Gagal menyimpan sesi: $e');
    }
  }

  Future<void> delete(String id) async {
    try {
      final dir = await _dir();
      final file = File('${dir.path}/$id.json');
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      debugPrint('Gagal menghapus sesi: $e');
    }
  }

  Future<void> rename(String id, String title) async {
    final s = await load(id);
    if (s != null) {
      s.title = title;
      s.updatedAt = DateTime.now();
      await save(s);
    }
  }

  Future<Session?> load(String id) async {
    try {
      final dir = await _dir();
      final file = File('${dir.path}/$id.json');
      if (!await file.exists()) return null;
      final raw = await file.readAsString();
      final session = Session.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      sanitize(session);
      return session;
    } catch (e) {
      debugPrint('Gagal memuat sesi: $e');
      return null;
    }
  }

  /// Semua sesi, terbaru di atas.
  Future<List<Session>> list() async {
    try {
      final dir = await _dir();
      final files = await dir
          .list()
          .where((e) => e is File && e.path.endsWith('.json'))
          .cast<File>()
          .toList();
      final result = <Session>[];
      for (final f in files) {
        try {
          final raw = await f.readAsString();
          final session = Session.fromJson(
            jsonDecode(raw) as Map<String, dynamic>,
          );
          sanitize(session);
          result.add(session);
        } catch (_) {
          // file rusak - lewati
        }
      }
      result.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return result;
    } catch (e) {
      debugPrint('Gagal memuat daftar sesi: $e');
      return <Session>[];
    }
  }

  /// Rapikan sesi lama: buang proposal tool tanpa hasil & tool tanpa usulan.
  static void sanitize(Session session) {
    final ids = <String>{};
    for (final m in session.messages) {
      if (m.role == 'tool' && m.toolCallId != null) {
        ids.add(m.toolCallId!);
      }
    }
    for (final m in session.messages) {
      if (m.role == 'assistant' && m.proposals.isNotEmpty) {
        m.proposals.removeWhere((p) => !ids.contains(p.id));
      }
    }
    final valid = <String>{};
    for (final m in session.messages) {
      if (m.role == 'assistant') {
        for (final p in m.proposals) {
          valid.add(p.id);
        }
      }
    }
    session.messages.removeWhere(
      (m) =>
          m.role == 'tool' &&
          !(m.toolCallId != null && valid.contains(m.toolCallId)),
    );
  }
}
