import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Blok kode dengan header bahasa + tombol salin.
class CodeBlock extends StatelessWidget {
  final String code;
  final String? lang;

  const CodeBlock({super.key, required this.code, this.lang});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark ? const Color(0xFF0B0F14) : const Color(0xFF282C34);
    final border = dark ? Colors.white24 : Colors.black26;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border, width: 0.8),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: Colors.white.withValues(alpha: 0.06),
            padding: const EdgeInsets.only(left: 12),
            child: Row(
              children: [
                Text(
                  (lang == null || lang!.isEmpty) ? 'kode' : lang!,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Colors.white70,
                    letterSpacing: 0.6,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.copy_rounded, size: 15),
                  color: Colors.white70,
                  tooltip: 'Salin kode',
                  visualDensity: VisualDensity.compact,
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: code));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Kode disalin'),
                          duration: Duration(seconds: 1),
                        ),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 340),
            child: SingleChildScrollView(
              scrollDirection: Axis.vertical,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: SelectableText(
                    code,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 13,
                      color: Color(0xFFE6EDF3),
                      height: 1.45,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
