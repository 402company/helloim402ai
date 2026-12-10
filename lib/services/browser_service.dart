import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:html/parser.dart' as html_parser;

/// Browser tool bawaan: AI bisa membuka halaman web dan mencari web
/// langsung dari dalam app, tanpa server MCP eksternal.
///
/// - fetchUrl: GET halaman, ekstrak teks bersih (script/style dibuang).
/// - searchWeb: lookup DuckDuckGo HTML (tanpa API key).
class BrowserService {
  static const _ua =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126 Mobile Safari/537.36';

  Map<String, String> get _headers => {
    'User-Agent': _ua,
    'Accept-Language': 'id-ID,id;q=0.9,en;q=0.8',
  };

  String _cleanText(String raw) {
    final doc = html_parser.parse(raw);
    for (final el in doc.querySelectorAll('script, style, noscript, svg')) {
      el.remove();
    }
    // Judul + isi terbaca, rapikan whitespace berlebih.
    final title = doc.querySelector('title')?.text.trim() ?? '';
    var body = doc.body?.text ?? doc.text ?? '';
    body = body
        .replaceAll(RegExp(r'[ \t\xa0]+'), ' ')
        .replaceAll(RegExp(r'\n\s*\n+'), '\n\n')
        .trim();
    final buf = StringBuffer();
    if (title.isNotEmpty) buf.writeln('Judul: $title\n');
    buf.write(body);
    return buf.toString();
  }

  /// Buka satu URL dan kembalikan teks halamannya (dipotong maks 30k char).
  Future<String> fetchUrl(String rawUrl) async {
    var url = rawUrl.trim();
    if (url.isEmpty) throw Exception('URL kosong');
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'https://$url';
    }
    final uri = Uri.parse(url);
    final resp = await http
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 30));
    if (resp.statusCode < 200 || resp.statusCode >= 400) {
      throw Exception('HTTP ${resp.statusCode} untuk $url');
    }
    var text = _cleanText(resp.body);
    if (text.trim().isEmpty) {
      throw Exception('Halaman kosong / tidak bisa dibaca: $url');
    }
    if (text.length > 30000) {
      text =
          '${text.substring(0, 30000)}\n\n[...dipotong, halaman terlalu panjang...]';
    }
    return text;
  }

  /// Cari web via DuckDuckGo (HTML), kembalikan daftar hasil teratas.
  Future<String> searchWeb(String query, {int maxResults = 8}) async {
    final q = query.trim();
    if (q.isEmpty) throw Exception('Query kosong');
    final uri = Uri.parse(
      'https://html.duckduckgo.com/html/?q=${Uri.encodeQueryComponent(q)}',
    );
    final resp = await http
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 30));
    if (resp.statusCode != 200) {
      throw Exception('Pencarian gagal (HTTP ${resp.statusCode})');
    }
    final doc = html_parser.parse(resp.body);
    final results = doc.querySelectorAll('.result');
    if (results.isEmpty) {
      throw Exception(
        'Tidak ada hasil. Coba kata kunci lain yang lebih spesifik.',
      );
    }
    final buf = StringBuffer('Hasil pencarian untuk: $q\n\n');
    var count = 0;
    for (final r in results) {
      if (count >= maxResults) break;
      final titleEl = r.querySelector('.result__a');
      final snippetEl = r.querySelector('.result__snippet');
      if (titleEl == null) continue;
      var link = titleEl.attributes['href'] ?? '';
      // DuckDuckGo memakai redirect /l/?uddg=<url-asli>
      final uddg = Uri.tryParse(link)?.queryParameters['uddg'];
      if (uddg != null && uddg.isNotEmpty) link = uddg;
      buf.writeln('${count + 1}. ${titleEl.text.trim()}');
      buf.writeln('   $link');
      final snippet = snippetEl?.text.trim() ?? '';
      if (snippet.isNotEmpty) buf.writeln('   $snippet');
      buf.writeln();
      count++;
    }
    if (count == 0) {
      throw Exception('Hasil pencarian kosong.');
    }
    return buf.toString().trim();
  }
}
