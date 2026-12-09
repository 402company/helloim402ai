import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/session_store.dart';
import '../services/workspace_service.dart';
import '../controllers/chat_coordinator.dart';

/// Layar riwayat sesi percakapan.
class SessionsScreen extends StatefulWidget {
  final SessionStore sessions;
  final WorkspaceService? workspace;
  final VoidCallback onOpen;

  const SessionsScreen({
    super.key,
    required this.sessions,
    this.workspace,
    required this.onOpen,
  });

  @override
  State<SessionsScreen> createState() => _SessionsScreenState();
}

class _SessionsScreenState extends State<SessionsScreen> {
  List<Session> _list = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await widget.sessions.list();
    if (mounted) {
      setState(() {
        _list = list;
        _loading = false;
      });
    }
  }

  String _fmtTime(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.day}/${t.month}/${t.year} ${two(t.hour)}:${two(t.minute)}';
  }

  Future<void> _rename(Session s) async {
    final ctrl = TextEditingController(text: s.title);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Sesi'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Nama sesi'),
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
    if (result != null && result.trim().isNotEmpty) {
      await widget.sessions.rename(s.id, result.trim());
      await _load();
    }
  }

  Future<void> _shareMd(Session s) async {
    final ws = widget.workspace;
    if (ws == null) return;
    final buf = StringBuffer('# ${s.title}\n\n');
    for (final m in s.messages) {
      buf.writeln('## ${m.role} — ${m.time.toLocal()}');
      buf.writeln();
      buf.writeln(m.text);
      buf.writeln();
    }
    try {
      final rel = 'chat/export-${DateTime.now().millisecondsSinceEpoch}.md';
      await ws.write(rel, buf.toString());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Tersimpan: $rel (bagikan dari tab Workspace)')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Gagal export: $e')));
    }
  }

  Future<void> _delete(Session s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Sesi?'),
        content: Text('"${s.title}" akan dihapus permanen.'),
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
      await widget.sessions.delete(s.id);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Riwayat', style: TextStyle(fontSize: 16)),
        actions: [
          IconButton(
            tooltip: 'Chat baru',
            icon: const Icon(Icons.add_comment_outlined),
            onPressed: () {
              ChatCoordinator.instance.fresh();
              widget.onOpen();
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _list.isEmpty
            ? ListView(
                children: [
                  const SizedBox(height: 120),
                  Center(
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.history_rounded,
                            size: 38,
                            color: scheme.outline,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Belum ada riwayat percakapan',
                          style: TextStyle(color: scheme.outline),
                        ),
                      ],
                    ),
                  ),
                ],
              )
            : ListView.builder(
                itemCount: _list.length,
                padding: const EdgeInsets.symmetric(vertical: 6),
                itemBuilder: (context, i) {
                  final s = _list[i];
                  return Card(
                    margin: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: ListTile(
                      leading: Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer.withValues(
                            alpha: 0.55,
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.forum_rounded,
                          size: 20,
                          color: scheme.primary,
                        ),
                      ),
                      title: Text(
                        s.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      subtitle: Text(
                        '${_fmtTime(s.updatedAt)} · ${s.messages.length} pesan',
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (v) {
                          if (v == 'rename') _rename(s);
                          if (v == 'share') _shareMd(s);
                          if (v == 'delete') _delete(s);
                        },
                        itemBuilder: (ctx) => [
                          const PopupMenuItem(
                            value: 'rename',
                            child: Text('Rename'),
                          ),
                          if (widget.workspace != null)
                            const PopupMenuItem(
                              value: 'share',
                              child: Text('Bagikan (.md)'),
                            ),
                          const PopupMenuItem(
                            value: 'delete',
                            child: Text('Hapus'),
                          ),
                        ],
                      ),
                      onTap: () {
                        ChatCoordinator.instance.open(s);
                        widget.onOpen();
                      },
                    ),
                  );
                },
              ),
      ),
    );
  }
}
