import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../services/workspace_service.dart';

/// Layar file manager workspace.
class WorkspaceScreen extends StatefulWidget {
  final WorkspaceService workspace;

  const WorkspaceScreen({super.key, required this.workspace});

  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen> {
  String _path = '';
  List<WorkspaceEntry> _entries = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final entries = await widget.workspace.list(_path);
      if (mounted) {
        setState(() {
          _entries = entries;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  void _toast(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _openFile(WorkspaceEntry e) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            FileEditorScreen(workspace: widget.workspace, path: e.relPath),
      ),
    );
    if (changed == true) _load();
  }

  Future<void> _showVersions(String rel) async {
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: FutureBuilder<List<String>>(
          future: widget.workspace.listVersions(rel),
          builder: (c, snap) {
            final versions = snap.data ?? const <String>[];
            if (snap.connectionState == ConnectionState.waiting) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (versions.isEmpty) {
              return const Padding(
                padding: EdgeInsets.all(20),
                child: Text('Belum ada versi tersimpan untuk file ini.'),
              );
            }
            return ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(8),
              children: [
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'Riwayat Versi File',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                for (final v in versions)
                  ListTile(
                    leading: const Icon(Icons.history_rounded),
                    title: Text(
                      v.split('.bak-').last,
                      style: const TextStyle(fontSize: 12.5),
                    ),
                    subtitle: const Text('Ketuk untuk memulihkan versi ini'),
                    onTap: () async {
                      Navigator.pop(ctx);
                      try {
                        await widget.workspace.restoreVersion(rel, v);
                        _toast('Versi dipulihkan: $rel');
                        await _load();
                      } catch (e) {
                        _toast('Gagal memulihkan: $e');
                      }
                    },
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _showSnapshots() async {
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: FutureBuilder<List<String>>(
          future: widget.workspace.listSnapshots(),
          builder: (c, snap) {
            final names = snap.data ?? const <String>[];
            return ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(8),
              children: [
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'Snapshot Proyek (versi "git ringan")',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.add_a_photo_rounded),
                  title: const Text('Buat snapshot sekarang'),
                  subtitle: const Text('Salinan seluruh workspace saat ini'),
                  onTap: () async {
                    Navigator.pop(ctx);
                    try {
                      final name = await widget.workspace.createSnapshot();
                      _toast('Snapshot dibuat: $name');
                    } catch (e) {
                      _toast('Gagal membuat snapshot: $e');
                    }
                  },
                ),
                for (final n in names)
                  ListTile(
                    leading: const Icon(Icons.folder_copy_outlined),
                    title: Text(n, style: const TextStyle(fontSize: 13)),
                    subtitle: const Text(
                      'Ketuk untuk memulihkan (menimpa workspace)',
                    ),
                    onTap: () async {
                      Navigator.pop(ctx);
                      try {
                        await widget.workspace.restoreSnapshot(n);
                        _toast('Snapshot dipulihkan: $n');
                        await _load();
                      } catch (e) {
                        _toast('Gagal memulihkan snapshot: $e');
                      }
                    },
                  ),
                if (names.isEmpty &&
                    snap.connectionState != ConnectionState.waiting)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 4, 16, 16),
                    child: Text('Belum ada snapshot.'),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _newFile() async {
    final ctrl = TextEditingController();
    final name = await _prompt('File Baru', 'nama.txt', ctrl);
    if (name == null) return;
    try {
      await widget.workspace.write(name, '');
      _toast('File dibuat: $name');
      await _load();
      _openFile(
        WorkspaceEntry(
          name: name.split('/').last,
          relPath: name,
          isDir: false,
          size: 0,
          modified: DateTime.now(),
        ),
      );
    } catch (e) {
      _toast('$e');
    }
  }

  Future<void> _newFolder() async {
    final ctrl = TextEditingController();
    final name = await _prompt('Folder Baru', 'folder_baru', ctrl);
    if (name == null) return;
    try {
      await widget.workspace.mkdir(name);
      _toast('Folder dibuat: $name');
      await _load();
    } catch (e) {
      _toast('$e');
    }
  }

  Future<String?> _prompt(
    String title,
    String hint,
    TextEditingController ctrl,
  ) async {
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    if (result == null) return null;
    final v = result.trim();
    if (v.isEmpty) return null;
    return _path.isEmpty ? v : '$_path/$v';
  }

  Future<void> _rename(WorkspaceEntry e) async {
    final ctrl = TextEditingController(text: e.name);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Nama baru'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (result == null || result.trim().isEmpty || result == e.name) return;
    try {
      await widget.workspace.rename(e.relPath, result.trim());
      _toast('Renamed');
      await _load();
    } catch (ex) {
      _toast('$ex');
    }
  }

  Future<void> _delete(WorkspaceEntry e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(e.isDir ? 'Hapus Folder?' : 'Hapus File?'),
        content: Text(
          '${e.relPath} akan dihapus${e.isDir ? ' beserta isinya' : ''}. Backup terakhir tetap disimpan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        await widget.workspace.delete(e.relPath);
        _toast('Dihapus: ${e.name}');
        await _load();
      } catch (ex) {
        _toast('$ex');
      }
    }
  }

  Future<void> _import() async {
    try {
      final files = await FilePicker.pickFiles();
      if (files.isEmpty) return;
      final f = files.first;
      Uint8List? bytes;
      try {
        bytes = await f.readAsBytes();
      } catch (_) {
        bytes = null;
      }
      if (bytes == null) {
        _toast('Gagal membaca file');
        return;
      }
      final rel = await widget.workspace.importBytes(f.name, bytes);
      _toast('Diimpor: $rel');
      await _load();
    } catch (e) {
      _toast('Gagal import: $e');
    }
  }

  String _fmtSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Workspace', style: TextStyle(fontSize: 16)),
        actions: [
          IconButton(
            tooltip: 'Folder baru',
            icon: const Icon(Icons.create_new_folder_outlined),
            onPressed: _newFolder,
          ),
          IconButton(
            tooltip: 'File baru',
            icon: const Icon(Icons.note_add_outlined),
            onPressed: _newFile,
          ),
          IconButton(
            tooltip: 'Import file',
            icon: const Icon(Icons.file_download_outlined),
            onPressed: _import,
          ),
          IconButton(
            tooltip: 'Snapshot proyek',
            icon: const Icon(Icons.history_rounded),
            onPressed: _showSnapshots,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          // Path bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
            child: Row(
              children: [
                if (_path.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                    tooltip: 'Naik',
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      final slash = _path.lastIndexOf('/');
                      setState(
                        () =>
                            _path = slash >= 0 ? _path.substring(0, slash) : '',
                      );
                      _load();
                    },
                  ),
                Expanded(
                  child: Text(
                    'workspace/$_path',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.error),
                      ),
                    ),
                  )
                : _entries.isEmpty
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.folder_open_rounded,
                          size: 48,
                          color: scheme.outline,
                        ),
                        SizedBox(height: 10),
                        Text(
                          'Folder kosong',
                          style: TextStyle(color: scheme.outline),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Buat file baru atau import dari HP kamu',
                          style: TextStyle(fontSize: 12, color: scheme.outline),
                        ),
                      ],
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView.builder(
                      itemCount: _entries.length,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemBuilder: (context, i) {
                        final e = _entries[i];
                        return ListTile(
                          dense: true,
                          leading: Icon(
                            e.isDir
                                ? Icons.folder_rounded
                                : Icons.description_outlined,
                            color: e.isDir ? Colors.amber : scheme.primary,
                          ),
                          title: Text(
                            e.name,
                            style: const TextStyle(fontSize: 14),
                          ),
                          subtitle: Text(
                            e.isDir ? 'folder' : _fmtSize(e.size),
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          trailing: PopupMenuButton<String>(
                            onSelected: (v) {
                              if (v == 'open') {
                                e.isDir
                                    ? setState(() {
                                        _path = e.relPath;
                                        _load();
                                      })
                                    : _openFile(e);
                              }
                              if (v == 'rename') _rename(e);
                              if (v == 'versions') _showVersions(e.relPath);
                              if (v == 'delete') _delete(e);
                            },
                            itemBuilder: (ctx) => [
                              PopupMenuItem(
                                value: 'open',
                                child: Text(e.isDir ? 'Buka' : 'Edit'),
                              ),
                              const PopupMenuItem(
                                value: 'rename',
                                child: Text('Rename'),
                              ),
                              if (!e.isDir)
                                const PopupMenuItem(
                                  value: 'versions',
                                  child: Text('Riwayat Versi'),
                                ),
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text('Hapus'),
                              ),
                            ],
                          ),
                          onTap: () {
                            if (e.isDir) {
                              setState(() => _path = e.relPath);
                              _load();
                            } else {
                              _openFile(e);
                            }
                          },
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Layar editor teks file.
class FileEditorScreen extends StatefulWidget {
  final WorkspaceService workspace;
  final String path;

  const FileEditorScreen({
    super.key,
    required this.workspace,
    required this.path,
  });

  @override
  State<FileEditorScreen> createState() => _FileEditorScreenState();
}

class _FileEditorScreenState extends State<FileEditorScreen> {
  late final TextEditingController _ctrl;
  bool _loading = true;
  String? _error;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController();
    _load();
  }

  Future<void> _load() async {
    try {
      final content = await widget.workspace.read(
        widget.path,
        maxChars: 1000000,
      );
      if (mounted) {
        setState(() {
          _ctrl.text = content;
          _loading = false;
          _dirty = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  Future<void> _save() async {
    try {
      await widget.workspace.write(widget.path, _ctrl.text);
      if (mounted) {
        setState(() => _dirty = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Tersimpan'),
            duration: Duration(seconds: 1),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Gagal: $e')));
      }
    }
  }

  Future<void> _restore() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pulihkan Backup?'),
        content: const Text(
          'Isi file akan dikembalikan ke versi terakhir sebelum diedit AI.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Pulihkan'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.workspace.restore(widget.path);
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('File dipulihkan dari backup')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.path,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14, fontFamily: 'monospace'),
        ),
        actions: [
          FutureBuilder<bool>(
            future: widget.workspace.hasBackup(widget.path),
            builder: (ctx, snap) {
              if (snap.data == true) {
                return IconButton(
                  tooltip: 'Pulihkan dari backup',
                  icon: const Icon(Icons.settings_backup_restore_rounded),
                  onPressed: _restore,
                );
              }
              return const SizedBox.shrink();
            },
          ),
          IconButton(
            tooltip: 'Simpan',
            icon: Icon(
              Icons.save_rounded,
              color: _dirty ? Theme.of(context).colorScheme.primary : null,
            ),
            onPressed: _save,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            )
          : Padding(
              padding: const EdgeInsets.all(10),
              child: TextField(
                controller: _ctrl,
                expands: true,
                minLines: null,
                maxLines: null,
                keyboardType: TextInputType.multiline,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13.5,
                  height: 1.5,
                ),
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  filled: false,
                  contentPadding: EdgeInsets.all(4),
                ),
                onChanged: (_) {
                  if (!_dirty) setState(() => _dirty = true);
                },
              ),
            ),
    );
  }
}
