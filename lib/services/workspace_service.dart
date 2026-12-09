import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Exception untuk operasi workspace.
class WorkspaceException implements Exception {
  final String message;
  WorkspaceException(this.message);

  @override
  String toString() => message;
}

/// Info satu entri file/folder.
class WorkspaceEntry {
  final String name;
  final String relPath;
  final bool isDir;
  final int size;
  final DateTime modified;

  WorkspaceEntry({
    required this.name,
    required this.relPath,
    required this.isDir,
    required this.size,
    required this.modified,
  });
}

/// Operasi file di workspace aplikasi (sandbox).
class WorkspaceService {
  Directory? _root;
  Directory? _backups;

  Future<Directory> root() async {
    if (_root != null) return _root!;
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/workspace');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _root = dir;
    return dir;
  }

  Future<Directory> _backupDir() async {
    if (_backups != null) return _backups!;
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/backups');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _backups = dir;
    return dir;
  }

  /// Normalisasi path relatif. Melempar [WorkspaceException] jika keluar workspace.
  String resolve(String rel) {
    var p = rel.replaceAll('\\', '/').trim();
    while (p.startsWith('/')) {
      p = p.substring(1);
    }
    final parts = p.split('/').where((e) => e.isNotEmpty && e != '.').toList();
    if (parts.any((e) => e == '..')) {
      throw WorkspaceException('Path tidak boleh keluar dari workspace');
    }
    if (parts.any((e) => e.contains('\x00'))) {
      throw WorkspaceException('Path tidak valid');
    }
    return parts.join('/');
  }

  Future<File> _file(String rel) async {
    final r = resolve(rel);
    if (r.isEmpty) throw WorkspaceException('Path file kosong');
    final rootPath = (await root()).path;
    return File('$rootPath/$r');
  }

  Future<Directory> _dirOf(String rel) async {
    final r = resolve(rel);
    final rootPath = (await root()).path;
    return Directory(r.isEmpty ? rootPath : '$rootPath/$r');
  }

  // ---------- Baca / tulis ----------

  Future<List<WorkspaceEntry>> list([String rel = '']) async {
    final dir = await _dirOf(rel);
    if (!await dir.exists()) {
      throw WorkspaceException('Folder tidak ada: /$rel');
    }
    final out = <WorkspaceEntry>[];
    await for (final entity in dir.list(followLinks: false)) {
      final name = entity.uri.pathSegments.isEmpty
          ? ''
          : entity.uri.pathSegments.last;
      if (name.isEmpty) continue;
      final stat = await entity.stat();
      out.add(
        WorkspaceEntry(
          name: name,
          relPath: rel.isEmpty ? name : '$rel/$name',
          isDir: entity is Directory,
          size: stat.size,
          modified: stat.modified,
        ),
      );
    }
    out.sort((a, b) {
      if (a.isDir != b.isDir) return a.isDir ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return out;
  }

  Future<String> read(String rel, {int maxChars = 50000}) async {
    final file = await _file(rel);
    if (!await file.exists()) {
      throw WorkspaceException('File tidak ada: $rel');
    }
    String content;
    try {
      content = await file.readAsString();
    } on FileSystemException {
      throw WorkspaceException('File bukan teks / tidak bisa dibaca: $rel');
    }
    if (content.length > maxChars) {
      return '${content.substring(0, maxChars)}\n\n...[dipotong, total ${content.length} karakter]';
    }
    return content;
  }

  Future<bool> exists(String rel) async {
    final r = resolve(rel);
    if (r.isEmpty) return true;
    final rootPath = (await root()).path;
    if (await File('$rootPath/$r').exists()) return true;
    return Directory('$rootPath/$r').exists();
  }

  /// Simpan salinan lama ke folder backup sebelum diubah.
  Future<void> _backup(String rel) async {
    final r = resolve(rel);
    if (r.isEmpty) return;
    final rootPath = (await root()).path;
    final src = File('$rootPath/$r');
    if (!await src.exists()) return;
    try {
      final bdir = await _backupDir();
      final dest = File('${bdir.path}/$r.bak');
      await dest.parent.create(recursive: true);
      await src.copy(dest.path);
      // Versi bertanda waktu (timeline): simpan maks 20 versi terakhir per file.
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final vdest = File('${bdir.path}/$r.bak-$stamp');
      await vdest.parent.create(recursive: true);
      await src.copy(vdest.path);
      await _pruneVersions(r);
    } catch (e) {
      debugPrint('Backup gagal: $e');
    }
  }

  Future<void> _pruneVersions(String rel) async {
    try {
      final bdir = await _backupDir();
      final prefix = '${bdir.path}/$rel.bak-';
      final versions = <File>[];
      await for (final e in bdir.list(recursive: true, followLinks: false)) {
        if (e is File && e.path.startsWith(prefix)) versions.add(e);
      }
      versions.sort((a, b) => b.path.compareTo(a.path));
      for (var i = 20; i < versions.length; i++) {
        await versions[i].delete();
      }
    } catch (_) {}
  }

  /// Daftar versi bertanda waktu untuk satu file (terbaru di atas).
  /// Nilai yang dikembalikan adalah path relatif terhadap folder backup.
  Future<List<String>> listVersions(String rel) async {
    try {
      final r = resolve(rel);
      final bdir = await _backupDir();
      final prefix = '${bdir.path}/$r.bak-';
      final out = <String>[];
      await for (final e in bdir.list(recursive: true, followLinks: false)) {
        if (e is File && e.path.startsWith(prefix)) {
          out.add(e.path.substring(bdir.path.length + 1));
        }
      }
      out.sort((a, b) => b.compareTo(a));
      return out;
    } catch (_) {
      return const [];
    }
  }

  /// Pulihkan isi file dari satu versi bertanda waktu.
  /// [versionRel] adalah nilai dari [listVersions].
  Future<void> restoreVersion(String rel, String versionRel) async {
    final bdir = await _backupDir();
    final src = File('${bdir.path}/$versionRel');
    if (!await src.exists()) {
      throw WorkspaceException('Versi file tidak ditemukan');
    }
    final r = resolve(rel);
    final rootPath = (await root()).path;
    final file = File('$rootPath/$r');
    await _backup(r);
    await file.parent.create(recursive: true);
    await src.copy(file.path);
  }

  // ---------- Snapshot proyek (versi "git ringan" tanpa terminal) ----------

  /// Salin seluruh workspace ke `snapshots/snap-<timestamp>/`.
  /// Mengembalikan nama folder snapshot.
  Future<String> createSnapshot() async {
    final rootDir = await root();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final name = 'snap-$stamp';
    final destRoot = Directory('${rootDir.path}/snapshots/$name');
    await destRoot.create(recursive: true);
    await for (final e in _walk(rootDir)) {
      if (e is! File) continue;
      final rel = _relOf(e.path);
      if (rel.isEmpty || rel.startsWith('snapshots/')) continue;
      final dest = File('${destRoot.path}/$rel');
      await dest.parent.create(recursive: true);
      await e.copy(dest.path);
    }
    return name;
  }

  /// Daftar nama snapshot yang ada (terbaru di atas).
  Future<List<String>> listSnapshots() async {
    try {
      final rootDir = await root();
      final dir = Directory('${rootDir.path}/snapshots');
      if (!await dir.exists()) return const [];
      final names = <String>[];
      await for (final e in dir.list(followLinks: false)) {
        if (e is Directory) names.add(e.uri.pathSegments.last);
      }
      names.sort((a, b) => b.compareTo(a));
      return names;
    } catch (_) {
      return const [];
    }
  }

  /// Timpa isi workspace dari sebuah snapshot.
  /// File yang tidak ada di snapshot dibiarkan (snapshot bersifat tambah-timpa).
  Future<void> restoreSnapshot(String name) async {
    final rootDir = await root();
    final dir = Directory('${rootDir.path}/snapshots/$name');
    if (!await dir.exists()) {
      throw WorkspaceException('Snapshot tidak ditemukan');
    }
    await for (final e in dir.list(recursive: true, followLinks: false)) {
      if (e is! File) continue;
      final rel = e.path.substring(dir.path.length + 1);
      final dest = File('${rootDir.path}/$rel');
      await _backup(rel);
      await dest.parent.create(recursive: true);
      await e.copy(dest.path);
    }
  }

  Future<void> write(String rel, String content) async {
    final r = resolve(rel);
    if (r.isEmpty) throw WorkspaceException('Path file kosong');
    await _backup(r);
    final file = await _file(r);
    await file.parent.create(recursive: true);
    await file.writeAsString(content, flush: true);
  }

  /// Terapkan edit cari-ganti. Mengembalikan jumlah kemunculan yang diganti.
  Future<int> edit(String rel, String oldText, String newText) async {
    if (oldText.isEmpty) {
      throw WorkspaceException('old_text kosong - tidak aman');
    }
    final content = await read(rel, maxChars: 1000000);
    final count = oldText.allMatches(content).length;
    if (count == 0) {
      throw WorkspaceException(
        'Tidak menemukan old_text di $rel. Baca file lagi untuk melihat isi terbaru.',
      );
    }
    await write(rel, content.replaceAll(oldText, newText));
    return count;
  }

  Future<void> delete(String rel) async {
    final r = resolve(rel);
    if (r.isEmpty)
      throw WorkspaceException('Tidak boleh menghapus workspace root');
    await _backup(r);
    final rootPath = (await root()).path;
    final asFile = File('$rootPath/$r');
    final asDir = Directory('$rootPath/$r');
    if (await asFile.exists()) {
      await asFile.delete();
    } else if (await asDir.exists()) {
      await asDir.delete(recursive: true);
    } else {
      throw WorkspaceException('Tidak ada untuk dihapus: $rel');
    }
  }

  Future<void> mkdir(String rel) async {
    final r = resolve(rel);
    if (r.isEmpty) return;
    final rootPath = (await root()).path;
    await Directory('$rootPath/$r').create(recursive: true);
  }

  /// Rename file/folder (nama baru, tetap di folder yang sama).
  Future<void> rename(String oldRel, String newName) async {
    final o = resolve(oldRel);
    if (o.isEmpty) throw WorkspaceException('Path kosong');
    final clean = newName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    if (clean.isEmpty) throw WorkspaceException('Nama tidak valid');
    final slash = o.lastIndexOf('/');
    final newRel = slash >= 0 ? '${o.substring(0, slash)}/$clean' : clean;
    final n = resolve(newRel);
    if (n == o) return;
    final rootPath = (await root()).path;
    final srcFile = File('$rootPath/$o');
    final srcDir = Directory('$rootPath/$o');
    final dst = '$rootPath/$n';
    if (await File(dst).exists() || await Directory(dst).exists()) {
      throw WorkspaceException('$clean sudah ada');
    }
    if (await srcFile.exists()) {
      await srcFile.rename(dst);
    } else if (await srcDir.exists()) {
      await srcDir.rename(dst);
    } else {
      throw WorkspaceException('Tidak ada untuk direname: $o');
    }
  }

  // ---------- Backup / undo ----------

  Future<bool> hasBackup(String rel) async {
    try {
      final r = resolve(rel);
      if (r.isEmpty) return false;
      final bdir = await _backupDir();
      return await File('${bdir.path}/$r.bak').exists();
    } catch (_) {
      return false;
    }
  }

  Future<String?> readBackup(String rel) async {
    try {
      final r = resolve(rel);
      final bdir = await _backupDir();
      final f = File('${bdir.path}/$r.bak');
      if (!await f.exists()) return null;
      return await f.readAsString();
    } catch (_) {
      return null;
    }
  }

  /// Kembalikan isi file dari backup terakhir.
  Future<void> restore(String rel) async {
    final content = await readBackup(rel);
    if (content == null) {
      throw WorkspaceException('Tidak ada backup untuk file ini');
    }
    final r = resolve(rel);
    final rootPath = (await root()).path;
    final file = File('$rootPath/$r');
    await file.parent.create(recursive: true);
    await file.writeAsString(content, flush: true);
  }

  Future<void> discardBackup(String rel) async {
    try {
      final r = resolve(rel);
      final bdir = await _backupDir();
      final f = File('${bdir.path}/$r.bak');
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  // ---------- Pencarian ----------

  /// Cari teks di seluruh file (atau subfolder [path]).
  /// Mengembalikan baris "path:line: isi" (maks 60 hasil).
  Future<List<String>> search(
    String query, {
    String? path,
    bool regex = false,
  }) async {
    if (query.trim().isEmpty) return <String>[];
    RegExp pattern;
    try {
      pattern = regex
          ? RegExp(query, caseSensitive: false)
          : RegExp(RegExp.escape(query), caseSensitive: false);
    } catch (_) {
      // regex tidak valid -> pakai literal
      pattern = RegExp(RegExp.escape(query), caseSensitive: false);
    }

    final startRel = (path ?? '').trim();
    final startDir = await _dirOf(startRel);
    if (!await startDir.exists()) {
      throw WorkspaceException('Folder tidak ada: $startRel');
    }

    final hits = <String>[];
    await for (final f in _walk(startDir)) {
      if (hits.length >= 60) break;
      if (f is! File) continue;
      final rel = _relOf(f.path);
      if (rel.isEmpty) continue;
      if (await f.length() > 512 * 1024) continue;
      String content;
      try {
        content = await f.readAsString();
      } catch (_) {
        continue; // biner / bukan teks
      }
      if (content.contains('\x00')) continue;
      final lines = content.split('\n');
      for (var i = 0; i < lines.length; i++) {
        if (hits.length >= 60) break;
        if (pattern.hasMatch(lines[i])) {
          var line = lines[i].trim();
          if (line.length > 160) line = '${line.substring(0, 160)}…';
          hits.add('$rel:${i + 1}: $line');
        }
      }
    }
    return hits;
  }

  /// Cari file berdasarkan pola nama (dukung wildcard *).
  Future<List<String>> find(String pattern) async {
    if (pattern.trim().isEmpty) return <String>[];
    final escaped = RegExp.escape(pattern).replaceAll(r'\*', '.*');
    RegExp re;
    try {
      re = RegExp('^$escaped\$', caseSensitive: false);
    } catch (_) {
      return <String>[];
    }

    final out = <String>[];
    await for (final f in _walk(await root())) {
      if (out.length >= 100) break;
      final rel = _relOf(f.path);
      if (rel.isEmpty) continue;
      final name = rel.split('/').last;
      if (re.hasMatch(name) || re.hasMatch(rel)) {
        out.add(rel);
      }
    }
    out.sort();
    return out;
  }

  Stream<FileSystemEntity> _walk(Directory dir, [int depth = 0]) async* {
    if (depth > 8) return;
    List<FileSystemEntity> items;
    try {
      items = await dir.list(followLinks: false).toList();
    } catch (_) {
      return;
    }
    for (final item in items) {
      if (item is File) {
        yield item;
      } else if (item is Directory) {
        yield* _walk(item, depth + 1);
      }
    }
  }

  String _relOf(String absPath) {
    final rootPath = _root?.path ?? '';
    if (rootPath.isEmpty) return absPath;
    var rel = absPath.startsWith(rootPath)
        ? absPath.substring(rootPath.length)
        : absPath;
    while (rel.startsWith('/')) {
      rel = rel.substring(1);
    }
    return rel;
  }

  /// Impor bytes dari luar ke dalam workspace.
  Future<String> importBytes(String name, List<int> bytes) async {
    var safe = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    if (safe.isEmpty) safe = 'file_import';
    final rootPath = (await root()).path;
    var target = '$rootPath/$safe';
    var counter = 1;
    while (await File(target).exists() || await Directory(target).exists()) {
      final dot = safe.lastIndexOf('.');
      if (dot > 0) {
        target =
            '$rootPath/${safe.substring(0, dot)} ($counter)${safe.substring(dot)}';
      } else {
        target = '$rootPath/$safe ($counter)';
      }
      counter++;
    }
    final file = File(target);
    await file.writeAsBytes(bytes, flush: true);
    return _relOf(file.path);
  }
}
