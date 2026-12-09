import 'package:flutter/material.dart';

import '../models/models.dart';

/// Tampilan diff merah/hijau untuk persetujuan edit file.
class DiffView extends StatelessWidget {
  final List<DiffLine> lines;

  const DiffView({super.key, required this.lines});

  @override
  Widget build(BuildContext context) {
    if (lines.isEmpty) {
      return const Text(
        '(tidak ada perubahan terdeteksi)',
        style: TextStyle(fontSize: 12, color: Colors.white70),
      );
    }

    final addCount = lines.where((l) => l.type == '+').length;
    final delCount = lines.where((l) => l.type == '-').length;

    // Batasi tampilan agar tidak terlalu panjang.
    const maxLines = 300;
    final visible = lines.length > maxLines
        ? <DiffLine>[
            ...lines.take(150),
            DiffLine(' ', '… (${lines.length - 300} baris lain dipotong) …'),
            ...lines.skip(lines.length - 150),
          ]
        : lines;

    return Container(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              children: [
                Text(
                  '$addCount tambah, $delCount hapus',
                  style: const TextStyle(fontSize: 11, color: Colors.white70),
                ),
                const Spacer(),
                const Text(
                  'PRATINJAU',
                  style: TextStyle(
                    fontSize: 10,
                    letterSpacing: 1.2,
                    color: Colors.white38,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Colors.white12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 260),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (final l in visible) _row(l)],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(DiffLine l) {
    Color bg;
    String prefix;
    switch (l.type) {
      case '+':
        bg = Colors.green.withValues(alpha: 0.16);
        prefix = '+ ';
        break;
      case '-':
        bg = Colors.red.withValues(alpha: 0.16);
        prefix = '- ';
        break;
      default:
        bg = Colors.transparent;
        prefix = '  ';
    }
    return Container(
      color: bg,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
      child: Text(
        '$prefix${l.text}',
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 12,
          height: 1.4,
          color: Color(0xFFD8DEE9),
        ),
      ),
    );
  }
}
