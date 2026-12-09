import 'dart:convert';

import 'package:flutter/material.dart';

import '../models/models.dart';

/// Kartu aktivitas tool yang sudah selesai / berjalan / ditolak.
class ToolCard extends StatefulWidget {
  final ChatMessage msg;

  const ToolCard({super.key, required this.msg});

  @override
  State<ToolCard> createState() => _ToolCardState();
}

class _ToolCardState extends State<ToolCard> {
  bool _open = false;

  String get _target {
    final raw = widget.msg.argsJson;
    if (raw == null || raw.isEmpty) return '';
    try {
      final j = jsonDecode(raw);
      if (j is Map) {
        for (final key in ['path', 'query', 'pattern']) {
          final v = j[key];
          if (v is String && v.isNotEmpty) return v;
        }
      }
    } catch (_) {}
    return '';
  }

  IconData get _icon {
    switch (widget.msg.toolName) {
      case 'read_file':
        return Icons.notes_rounded;
      case 'list_files':
        return Icons.folder_copy_rounded;
      case 'search_files':
      case 'find_files':
        return Icons.search_rounded;
      case 'write_file':
        return Icons.edit_note_rounded;
      case 'edit_file':
        return Icons.create_rounded;
      case 'delete_file':
        return Icons.delete_rounded;
      case 'create_folder':
        return Icons.create_new_folder_rounded;
      default:
        return Icons.build_rounded;
    }
  }

  Color _statusColor(ColorScheme scheme) {
    switch (widget.msg.toolStatus) {
      case 'error':
        return scheme.error;
      case 'rejected':
        return Colors.orange;
      case 'running':
        return scheme.primary;
      default:
        return scheme.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final m = widget.msg;
    final color = _statusColor(scheme);
    final target = _target;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 3),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 10),
          childrenPadding: const EdgeInsets.only(
            left: 14,
            right: 14,
            bottom: 10,
          ),
          leading: m.toolStatus == 'running'
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: color,
                  ),
                )
              : Icon(_icon, size: 18, color: color),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  toolLabel(m.toolName ?? '') +
                      (target.isNotEmpty ? ' · $target' : ''),
                  style: const TextStyle(fontSize: 13),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (m.toolStatus == 'rejected')
                const Text(
                  'DITOLAK',
                  style: TextStyle(
                    fontSize: 10,
                    color: Colors.orange,
                    letterSpacing: 1,
                  ),
                ),
              if (m.toolStatus == 'error')
                Text(
                  'GAGAL',
                  style: TextStyle(
                    fontSize: 10,
                    color: scheme.error,
                    letterSpacing: 1,
                  ),
                ),
            ],
          ),
          onExpansionChanged: (v) => setState(() => _open = v),
          children: [
            if (m.text.isNotEmpty)
              SelectableText(
                m.text.length > 4000
                    ? '${m.text.substring(0, 4000)}\n…'
                    : m.text,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  height: 1.4,
                ),
              )
            else
              const Text(
                '…',
                style: TextStyle(fontSize: 12, color: Colors.white54),
              ),
          ],
        ),
      ),
    );
  }
}
