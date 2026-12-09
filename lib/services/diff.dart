import '../models/models.dart';

/// Hasil diff baris-per-baris sederhana (LCS).
class DiffResult {
  final List<DiffLine> lines;
  final bool tooBig;

  DiffResult(this.lines, {this.tooBig = false});
}

/// Hitung diff antara dua teks berdasarkan baris.
/// Mengembalikan baris dengan tipe ' ' (sama), '-' (hapus), '+' (tambah).
DiffResult computeDiff(String oldText, String newText) {
  if (oldText == newText) return DiffResult(<DiffLine>[]);

  final a = oldText.split('\n');
  final b = newText.split('\n');

  // Batasi ukuran agar DP O(n*m) tetap ringan.
  if (a.length > 700 || b.length > 700) {
    return DiffResult(<DiffLine>[], tooBig: true);
  }

  final n = a.length;
  final m = b.length;
  final dp = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      if (a[i] == b[j]) {
        dp[i][j] = dp[i + 1][j + 1] + 1;
      } else {
        final down = dp[i + 1][j];
        final right = dp[i][j + 1];
        dp[i][j] = down >= right ? down : right;
      }
    }
  }

  final out = <DiffLine>[];
  var i = 0;
  var j = 0;
  while (i < n && j < m) {
    if (a[i] == b[j]) {
      out.add(DiffLine(' ', a[i]));
      i++;
      j++;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      out.add(DiffLine('-', a[i]));
      i++;
    } else {
      out.add(DiffLine('+', b[j]));
      j++;
    }
  }
  while (i < n) {
    out.add(DiffLine('-', a[i]));
    i++;
  }
  while (j < m) {
    out.add(DiffLine('+', b[j]));
    j++;
  }
  return DiffResult(out);
}
