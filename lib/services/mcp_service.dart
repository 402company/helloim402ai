import 'dart:convert';

import 'package:http/http.dart' as http;

/// MCP client ringan (JSON-RPC over HTTP).
///
/// Server MCP (Model Context Protocol) menyediakan tool eksternal:
/// app memanggil `tools/list` untuk dapat daftar tool + skemanya, lalu
/// `tools/call` untuk menjalankannya. Nama tool dinamespace-kan menjadi
/// `mcp__<nama>` supaya tidak tabrakan dengan tool bawaan app.
class McpService {
  final String url;

  McpService(this.url);

  Uri get _uri => Uri.parse(url);

  Future<Map<String, dynamic>> _rpc(
    String method,
    Map<String, dynamic> params, {
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final resp = await http
        .post(
          _uri,
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode({
            'jsonrpc': '2.0',
            'id': DateTime.now().millisecondsSinceEpoch,
            'method': method,
            'params': params,
          }),
        )
        .timeout(timeout);
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('MCP HTTP ${resp.statusCode}: ${resp.body}');
    }
    final decoded = jsonDecode(resp.body);
    if (decoded is Map<String, dynamic>) {
      if (decoded['error'] != null) {
        throw Exception('MCP error: ${decoded['error']}');
      }
      final result = decoded['result'];
      if (result is Map<String, dynamic>) return result;
    }
    return <String, dynamic>{};
  }

  /// Daftar tool MCP sebagai skema siap-kirim ke model
  /// (bentuk disesuaikan apiMode: openai / anthropic).
  Future<List<Map<String, dynamic>>> fetchToolSchemas(String apiMode) async {
    if (url.trim().isEmpty) return const [];
    final result = await _rpc('tools/list', const {});
    final tools = result['tools'];
    if (tools is! List) return const [];
    final out = <Map<String, dynamic>>[];
    for (final t in tools) {
      if (t is! Map) continue;
      final name = '${t['name'] ?? ''}';
      if (name.isEmpty) continue;
      final desc = '${t['description'] ?? ''}';
      final schema = t['inputSchema'] is Map
          ? Map<String, dynamic>.from(t['inputSchema'] as Map)
          : <String, dynamic>{
              'type': 'object',
              'properties': <String, dynamic>{},
            };
      if (apiMode == 'anthropic') {
        out.add({
          'name': 'mcp__$name',
          'description': desc,
          'input_schema': schema,
        });
      } else {
        out.add({
          'type': 'function',
          'function': {
            'name': 'mcp__$name',
            'description': desc,
            'parameters': schema,
          },
        });
      }
    }
    return out;
  }

  /// Jalankan satu tool MCP, kembalikan teks hasilnya untuk model.
  Future<String> callTool(String name, Map<String, dynamic> args) async {
    final result = await _rpc('tools/call', {
      'name': name,
      'arguments': args,
    }, timeout: const Duration(seconds: 90));
    final content = result['content'];
    if (content is List) {
      final texts = <String>[];
      for (final c in content) {
        if (c is Map && c['text'] != null) texts.add('${c['text']}');
      }
      if (texts.isNotEmpty) return texts.join('\n');
    }
    return jsonEncode(result);
  }
}
