import 'package:codeagent/services/diff.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('computeDiff', () {
    test('teks identik menghasilkan diff kosong', () {
      final r = computeDiff('sama\naja', 'sama\naja');
      expect(r.lines, isEmpty);
      expect(r.tooBig, isFalse);
    });

    test('penambahan baris ditandai +', () {
      final r = computeDiff('a\nb', 'a\nb\nc');
      expect(r.lines.any((l) => l.type == '+' && l.text == 'c'), isTrue);
      expect(r.lines.any((l) => l.type == '-'), isFalse);
    });

    test('penghapusan baris ditandai -', () {
      final r = computeDiff('a\nb\nc', 'a\nc');
      expect(r.lines.any((l) => l.type == '-' && l.text == 'b'), isTrue);
      expect(r.lines.any((l) => l.type == '+'), isFalse);
    });

    test('perubahan baris menghasilkan pasang - dan +', () {
      final r = computeDiff('print("halo")', 'print("dunia")');
      expect(r.lines.any((l) => l.type == '-'), isTrue);
      expect(r.lines.any((l) => l.type == '+'), isTrue);
    });

    test('diff besar ditandai tooBig', () {
      final old = List.generate(800, (i) => 'baris $i').join('\n');
      final r = computeDiff(old, '$old\nbaru');
      expect(r.tooBig, isTrue);
    });

    test('diff rekonstruksi teks baru dengan benar', () {
      const old = 'x\ny\nz';
      const neu = 'x\n1\ny\n2\nz';
      final r = computeDiff(old, neu);
      final rebuilt = <String>[];
      for (final l in r.lines) {
        if (l.type != '-') rebuilt.add(l.text);
      }
      expect(rebuilt.join('\n'), neu);
    });
  });
}
