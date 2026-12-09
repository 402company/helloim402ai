import 'package:flutter/material.dart';

import '../controllers/chat_controller.dart';
import '../models/models.dart';
import 'diff_view.dart';

/// Kartu persetujuan: AI mau mengubah file -> user approve/reject.
class ApprovalCard extends StatelessWidget {
  final ChatMessage msg;
  final ChatController ctrl;

  const ApprovalCard({super.key, required this.msg, required this.ctrl});

  String get _title {
    switch (msg.toolName) {
      case 'write_file':
        return 'AI ingin menulis file';
      case 'edit_file':
        return 'AI ingin mengedit file';
      case 'delete_file':
        return 'AI ingin menghapus';
      case 'create_folder':
        return 'AI ingin membuat folder';
      default:
        return 'AI ingin mengubah workspace';
    }
  }

  String get _path {
    final raw = msg.argsJson ?? '';
    // argsJson sudah berupa JSON pretty, cukup cari baris "path"
    final match = RegExp(r'"path"\s*:\s*"([^"]*)"').firstMatch(raw);
    return match?.group(1) ?? '';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDelete = msg.toolName == 'delete_file';
    final accent = isDelete ? scheme.error : Colors.orange;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isDelete
                    ? Icons.warning_amber_rounded
                    : Icons.gpp_maybe_outlined,
                color: accent,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
          if (_path.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 28),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  _path,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ),
          if (msg.diff != null && msg.diff!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: DiffView(lines: msg.diff!),
            )
          else if (isDelete)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'File/folder ini akan dihapus. Backup terakhir tetap disimpan dan bisa dipulihkan dari editor file.',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton(
                onPressed: () =>
                    ctrl.resolveApproval(msg.id, ApprovalDecision(false)),
                child: const Text('Tolak'),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: isDelete ? scheme.error : scheme.primary,
                ),
                onPressed: () =>
                    ctrl.resolveApproval(msg.id, ApprovalDecision(true)),
                icon: const Icon(Icons.check_rounded, size: 18),
                label: const Text('Setujui'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
