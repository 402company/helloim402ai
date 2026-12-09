import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;

import '../controllers/chat_controller.dart';
import '../models/models.dart';
import 'approval_card.dart';
import 'code_block.dart';
import 'plan_card.dart';
import 'tool_card.dart';

/// Builder untuk tag <pre> (fenced code block) -> CodeBlock dengan tombol salin.
class _PreBuilder extends MarkdownElementBuilder {
  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    var lang = '';
    final children = element.children;
    if (children != null) {
      for (final child in children) {
        if (child is md.Element && child.tag == 'code') {
          final cls = child.attributes['class'] ?? '';
          if (cls.startsWith('language-')) {
            lang = cls.substring('language-'.length);
          }
        }
      }
    }
    return CodeBlock(code: element.textContent, lang: lang);
  }
}

/// Satu bubble pesan di layar chat.
class MessageBubble extends StatelessWidget {
  final ChatMessage msg;
  final ChatController ctrl;
  final bool isLastAssistant;
  final VoidCallback? onRegenerate;
  final void Function(String newText)? onEditUser;

  const MessageBubble({
    super.key,
    required this.msg,
    required this.ctrl,
    this.isLastAssistant = false,
    this.onRegenerate,
    this.onEditUser,
  });

  @override
  Widget build(BuildContext context) {
    switch (msg.role) {
      case 'user':
        return _buildUser(context);
      case 'assistant':
        return _buildAssistant(context);
      case 'tool':
        return _buildTool(context);
      case 'error':
      default:
        return _buildError(context);
    }
  }

  // ---------- User ----------

  Widget _buildUser(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerRight,
      child: GestureDetector(
        onLongPress: onEditUser == null || ctrl.running
            ? null
            : () => _editUserDialog(context),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 340),
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.primaryContainer.withValues(alpha: 0.75),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(16),
              bottomLeft: Radius.circular(16),
              bottomRight: Radius.circular(4),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (msg.images.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [for (final img in msg.images) _thumb(img)],
                  ),
                ),
              if (msg.files.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final f in msg.files)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.attach_file,
                                size: 13,
                                color: Colors.white70,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                f.path,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              if (msg.text.isNotEmpty)
                SelectableText(
                  msg.text,
                  style: const TextStyle(fontSize: 14.5, height: 1.45),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _thumb(ImgAttach img) {
    Uint8List? bytes;
    try {
      bytes = base64Decode(img.data);
    } catch (_) {
      bytes = null;
    }
    if (bytes == null) return const SizedBox.shrink();
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.memory(
        bytes,
        width: 120,
        height: 120,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const SizedBox(
          width: 120,
          height: 60,
          child: Center(child: Icon(Icons.broken_image_outlined)),
        ),
      ),
    );
  }

  Future<void> _editUserDialog(BuildContext context) async {
    final controller = TextEditingController(text: msg.text);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit & Kirim Ulang'),
        content: SizedBox(
          width: double.maxFinite,
          child: TextField(
            controller: controller,
            maxLines: 8,
            minLines: 3,
            decoration: const InputDecoration(
              hintText: 'Ubah pesanmu lalu kirim ulang',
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
            child: const Text('Kirim Ulang'),
          ),
        ],
      ),
    );
    if (result != null && result.trim().isNotEmpty) {
      onEditUser?.call(result);
    }
  }

  // ---------- Assistant ----------

  Widget _buildAssistant(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = msg.text;
    final empty = text.trim().isEmpty;

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420),
        margin: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (empty)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text('Berpikir...', style: TextStyle(fontSize: 13)),
                  ],
                ),
              )
            else
              MarkdownBody(
                data: text,
                selectable: true,
                builders: {'pre': _PreBuilder()},
                styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context))
                    .copyWith(
                      p: const TextStyle(fontSize: 14.5, height: 1.5),
                      code: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                        backgroundColor: Color(0x22000000),
                      ),
                      codeblockDecoration: const BoxDecoration(),
                    ),
              ),
            if (msg.usage != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '↑ ${msg.usage!.input} · ↓ ${msg.usage!.output} token',
                  style: TextStyle(fontSize: 10.5, color: scheme.outline),
                ),
              ),
            if (!empty)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _iconAction(
                    context,
                    icon: Icons.copy_rounded,
                    tooltip: 'Salin jawaban',
                    onTap: () async {
                      await Clipboard.setData(ClipboardData(text: text));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Jawaban disalin'),
                            duration: Duration(seconds: 1),
                          ),
                        );
                      }
                    },
                  ),
                  if (isLastAssistant && onRegenerate != null)
                    _iconAction(
                      context,
                      icon: Icons.refresh_rounded,
                      tooltip: 'Buat ulang jawaban',
                      onTap: onRegenerate!,
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _iconAction(
    BuildContext context, {
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(
            icon,
            size: 15,
            color: Theme.of(context).colorScheme.outline,
          ),
        ),
      ),
    );
  }

  // ---------- Tool ----------

  Widget _buildTool(BuildContext context) {
    if (msg.toolStatus == 'pending') {
      if (msg.plan != null) {
        return PlanCard(msg: msg, ctrl: ctrl);
      }
      return ApprovalCard(msg: msg, ctrl: ctrl);
    }
    return ToolCard(msg: msg);
  }

  // ---------- Error ----------

  Widget _buildError(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.error.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.error.withValues(alpha: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, color: scheme.error, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: SelectableText(
              msg.text,
              style: TextStyle(fontSize: 13, color: scheme.error),
            ),
          ),
        ],
      ),
    );
  }
}
