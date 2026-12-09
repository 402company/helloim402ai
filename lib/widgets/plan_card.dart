import 'package:flutter/material.dart';

import '../controllers/chat_controller.dart';
import '../models/models.dart';

/// Kartu rencana kerja (Plan Mode): tampil, approve/edit/regenerate/reject.
class PlanCard extends StatelessWidget {
  final ChatMessage msg;
  final ChatController ctrl;

  const PlanCard({super.key, required this.msg, required this.ctrl});

  Future<void> _editPlan(BuildContext context) async {
    final controller = TextEditingController(
      text: (msg.plan?.steps ?? []).join('\n'),
    );
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Rencana'),
        content: SizedBox(
          width: double.maxFinite,
          child: TextField(
            controller: controller,
            maxLines: 12,
            minLines: 6,
            decoration: const InputDecoration(
              hintText: 'Satu langkah per baris...',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (result != null && result.trim().isNotEmpty) {
      ctrl.resolveApproval(msg.id, ApprovalDecision(true, note: result.trim()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final plan = msg.plan;
    final steps = plan?.steps ?? <String>[];
    final status = plan?.status ?? 'pending';
    final pending = status == 'pending';

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.checklist_rtl_rounded,
                color: scheme.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Rencana Kerja',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
              ),
              if (!pending)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: status == 'approved' || status == 'revised'
                        ? Colors.green.withValues(alpha: 0.2)
                        : Colors.orange.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    status == 'approved'
                        ? 'DISETUJUI'
                        : status == 'revised'
                        ? 'REVISI DISETUJUI'
                        : 'DITOLAK',
                    style: TextStyle(
                      fontSize: 10,
                      letterSpacing: 1,
                      color: status == 'rejected'
                          ? Colors.orange
                          : Colors.greenAccent,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (steps.isEmpty)
            Text(
              '(rencana kosong)',
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            )
          else
            for (var i = 0; i < steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 20,
                      height: 20,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.25),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        steps[i],
                        style: const TextStyle(fontSize: 13, height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
          if (plan?.revised != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Revisi user:\n${plan!.revised}',
                style: const TextStyle(
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          if (pending) ...[
            const SizedBox(height: 10),
            Text(
              'AI menunggu persetujuanmu sebelum menyentuh file.',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: () =>
                      ctrl.resolveApproval(msg.id, ApprovalDecision(false)),
                  child: const Text('Tolak'),
                ),
                OutlinedButton.icon(
                  onPressed: () => ctrl.resolveApproval(
                    msg.id,
                    ApprovalDecision(false, note: 'regenerate'),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Buat Ulang'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _editPlan(context),
                  icon: const Icon(Icons.edit_rounded, size: 16),
                  label: const Text('Edit'),
                ),
                FilledButton.icon(
                  onPressed: () =>
                      ctrl.resolveApproval(msg.id, ApprovalDecision(true)),
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: const Text('Setuju & Eksekusi'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
