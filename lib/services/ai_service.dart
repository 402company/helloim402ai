import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/models.dart';

/// Exception jaringan/API dengan pesan yang bisa ditampilkan.
class AiException implements Exception {
  final String message;
  final int? statusCode;

  AiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

/// Callback event selama streaming jawaban.
class ToolEventSink {
  final void Function(String text) onText;
  final void Function(ToolProposal tool) onToolDone;
  final void Function(UsageData usage) onUsage;

  ToolEventSink({
    required this.onText,
    required this.onToolDone,
    required this.onUsage,
  });
}

/// Klien API untuk OpenAI-compatible dan Anthropic.
class AiService {
  /// Susun endpoint dari base URL user.
  /// - Base URL sudah punya path (mis. https://openrouter.ai/api/v1) -> langsung + suffix.
  /// - Base URL polos (mis. https://api.deepseek.com) -> tambahkan /v1.
  String endpoint(AppSettings s, String suffix) {
    var base = s.baseUrl.trim();
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    final uri = Uri.tryParse(base);
    final hasPath = uri != null && uri.path.isNotEmpty && uri.path != '/';
    if (hasPath) return '$base$suffix';
    return '$base/v1$suffix';
  }

  Map<String, String> _headers(AppSettings s) {
    final mode = apiModeFromString(s.apiMode);
    final h = <String, String>{
      'content-type': 'application/json',
      'accept': 'application/json',
    };
    if (mode == ApiMode.anthropic) {
      h['x-api-key'] = s.apiKey.trim();
      h['anthropic-version'] = '2023-06-01';
    } else if (s.apiKey.trim().isNotEmpty) {
      h['authorization'] = 'Bearer ${s.apiKey.trim()}';
    }
    return h;
  }

  static String snippet(String s) {
    final oneLine = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    return oneLine.length > 300 ? '${oneLine.substring(0, 300)}…' : oneLine;
  }

  /// Ambil daftar model dari server (`GET /models`).
  Future<List<String>> fetchModels(AppSettings s) async {
    final url = endpoint(s, '/models');
    final uri = Uri.tryParse(url);
    if (uri == null) throw AiException('Base URL tidak valid: $url');
    final client = http.Client();
    try {
      final req = http.Request('GET', uri);
      req.headers.addAll(_headers(s));
      final resp = await http.Response.fromStream(await client.send(req));
      if (resp.statusCode != 200) {
        throw AiException(
          'HTTP ${resp.statusCode}: ${snippet(resp.body)}',
          statusCode: resp.statusCode,
        );
      }
      final j = jsonDecode(resp.body);
      final data = (j is Map && j['data'] is List)
          ? j['data'] as List
          : <dynamic>[];
      final ids = <String>[];
      for (final item in data) {
        if (item is String) {
          ids.add(item);
        } else if (item is Map && item['id'] != null) {
          ids.add('${item['id']}');
        }
      }
      if (ids.isEmpty) {
        throw AiException('Server tidak mengembalikan daftar model');
      }
      ids.sort();
      return ids;
    } finally {
      client.close();
    }
  }

  /// Kirim chat dan streaming jawaban.
  Future<void> streamChat({
    required AppSettings settings,
    required String system,
    required List<Map<String, dynamic>> messages,
    required List<Map<String, dynamic>> tools,
    required ToolEventSink sink,
    required http.Client client,
  }) async {
    final mode = apiModeFromString(settings.apiMode);
    final uri = Uri.parse(
      mode == ApiMode.anthropic
          ? endpoint(settings, '/messages')
          : endpoint(settings, '/chat/completions'),
    );

    Map<String, dynamic> body;
    if (mode == ApiMode.anthropic) {
      body = <String, dynamic>{
        'model': settings.model,
        'max_tokens': settings.maxTokens,
        'temperature': settings.temperature,
        'stream': true,
        if (system.trim().isNotEmpty) 'system': system,
        'messages': messages,
        if (tools.isNotEmpty) 'tools': tools,
      };
    } else {
      body = <String, dynamic>{
        'model': settings.model,
        'max_tokens': settings.maxTokens,
        'temperature': settings.temperature,
        'stream': true,
        'stream_options': {'include_usage': true},
        'messages': messages,
        if (tools.isNotEmpty) 'tools': tools,
        if (tools.isNotEmpty) 'tool_choice': 'auto',
      };
    }

    // Kirim dengan retry untuk kompatibilitas provider yang berbeda-beda.
    http.StreamedResponse? resp;
    String errBody = '';
    for (var attempt = 0; attempt < 3; attempt++) {
      final req = http.Request('POST', uri);
      req.headers.addAll(_headers(settings));
      req.body = jsonEncode(body);
      resp = await client.send(req).timeout(const Duration(seconds: 30));
      if (resp.statusCode == 200) break;
      errBody = await resp.stream.bytesToString();
      final fix = _compatFix(resp.statusCode, errBody, body);
      if (fix == null) {
        throw AiException(
          'HTTP ${resp.statusCode}: $errBody'.replaceAll(RegExp(r'\s+'), ' '),
          statusCode: resp.statusCode,
        );
      }
      body = fix;
    }
    if (resp == null || resp.statusCode != 200) {
      throw AiException('Gagal terhubung ke server');
    }

    if (mode == ApiMode.anthropic) {
      await _parseAnthropic(resp, sink);
    } else {
      await _parseOpenAi(resp, sink);
    }
  }

  /// Perbaikan body untuk provider yang menolak field tertentu.
  Map<String, dynamic>? _compatFix(
    int status,
    String errBody,
    Map<String, dynamic> body,
  ) {
    if (status != 400 && status != 422) return null;
    final b = Map<String, dynamic>.from(body);
    if (errBody.contains('stream_options') && b.containsKey('stream_options')) {
      b.remove('stream_options');
      return b;
    }
    if (errBody.contains('max_completion_tokens') &&
        b.containsKey('max_tokens')) {
      b['max_completion_tokens'] = b.remove('max_tokens');
      return b;
    }
    if (errBody.contains('temperature') && b.containsKey('temperature')) {
      b.remove('temperature');
      return b;
    }
    if (errBody.contains('tool_choice') && b.containsKey('tool_choice')) {
      b.remove('tool_choice');
      return b;
    }
    return null;
  }

  Future<void> _parseOpenAi(
    http.StreamedResponse resp,
    ToolEventSink sink,
  ) async {
    ToolProposal? cur;
    var curIndex = -1;

    void flush() {
      if (cur == null) return;
      if (cur!.id.isEmpty) {
        cur!.id = 'call_${cur!.name}_${DateTime.now().microsecondsSinceEpoch}';
      }
      sink.onToolDone(cur!);
      cur = null;
    }

    await for (final raw
        in resp.stream
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
      if (raw.isEmpty || !raw.startsWith('data:')) continue;
      final data = raw.substring(5).trim();
      if (data == '[DONE]') break;
      Map<String, dynamic> j;
      try {
        final decoded = jsonDecode(data);
        if (decoded is! Map<String, dynamic>) continue;
        j = decoded;
      } catch (_) {
        continue;
      }

      if (j['error'] != null) {
        final err = j['error'];
        final msg = err is Map ? '${err['message']}' : '$err';
        throw AiException('Error dari server: $msg');
      }

      final usage = j['usage'];
      if (usage is Map) {
        sink.onUsage(
          UsageData(
            input:
                (usage['prompt_tokens'] as num?)?.toInt() ??
                (usage['input_tokens'] as num?)?.toInt() ??
                0,
            output:
                (usage['completion_tokens'] as num?)?.toInt() ??
                (usage['output_tokens'] as num?)?.toInt() ??
                0,
          ),
        );
      }

      final choices = j['choices'];
      if (choices is! List || choices.isEmpty) continue;
      final ch = choices[0];
      if (ch is! Map) continue;

      final delta = ch['delta'];
      if (delta is Map) {
        final content = delta['content'];
        if (content is String && content.isNotEmpty) {
          sink.onText(content);
        }
        final tcs = delta['tool_calls'];
        if (tcs is List) {
          for (final tc in tcs) {
            if (tc is! Map) continue;
            final idx = (tc['index'] as num?)?.toInt() ?? 0;
            if (idx != curIndex) {
              flush();
              curIndex = idx;
              cur = ToolProposal(id: '', name: '', args: '');
            }
            final id = tc['id'];
            if (id is String && id.isNotEmpty && cur!.id.isEmpty) {
              cur!.id = id;
            }
            final fn = tc['function'];
            if (fn is Map) {
              final name = fn['name'];
              if (name is String && name.isNotEmpty && cur!.name.isEmpty) {
                cur!.name = name;
              }
              final args = fn['arguments'];
              if (args is String) cur!.args += args;
            }
          }
        }
      }

      // Beberapa provider mengirim pesan final tanpa delta.
      final message = ch['message'];
      if (message is Map) {
        final content = message['content'];
        if (content is String && content.isNotEmpty && delta is! Map) {
          sink.onText(content);
        }
      }
    }
    flush();
  }

  Future<void> _parseAnthropic(
    http.StreamedResponse resp,
    ToolEventSink sink,
  ) async {
    var inputTokens = 0;
    ToolProposal? cur;
    var stop = false;

    void flush() {
      if (cur == null) return;
      if (cur!.id.isEmpty) {
        cur!.id = 'toolu_${DateTime.now().microsecondsSinceEpoch}';
      }
      sink.onToolDone(cur!);
      cur = null;
    }

    await for (final raw
        in resp.stream
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
      if (stop) break;
      if (raw.isEmpty || !raw.startsWith('data:')) continue;
      final data = raw.substring(5).trim();
      if (data.isEmpty || data == '[DONE]') break;
      Map<String, dynamic> j;
      try {
        final decoded = jsonDecode(data);
        if (decoded is! Map<String, dynamic>) continue;
        j = decoded;
      } catch (_) {
        continue;
      }

      switch (j['type']) {
        case 'message_start':
          final message = j['message'];
          if (message is Map && message['usage'] is Map) {
            inputTokens =
                (message['usage']['input_tokens'] as num?)?.toInt() ?? 0;
          }
          break;
        case 'content_block_start':
          final block = j['content_block'];
          if (block is Map && block['type'] == 'tool_use') {
            flush();
            cur = ToolProposal(
              id: '${block['id'] ?? ''}',
              name: '${block['name'] ?? ''}',
              args: '',
            );
          }
          break;
        case 'content_block_delta':
          final delta = j['delta'];
          if (delta is Map) {
            if (delta['type'] == 'text_delta') {
              final text = delta['text'];
              if (text is String && text.isNotEmpty) sink.onText(text);
            } else if (delta['type'] == 'input_json_delta') {
              final partial = delta['partial_json'];
              if (partial is String && cur != null) cur!.args += partial;
            }
          }
          break;
        case 'content_block_stop':
          flush();
          break;
        case 'message_delta':
          final usage = j['usage'];
          if (usage is Map) {
            sink.onUsage(
              UsageData(
                input: inputTokens,
                output: (usage['output_tokens'] as num?)?.toInt() ?? 0,
              ),
            );
          }
          break;
        case 'message_stop':
          flush();
          stop = true;
          break;
        case 'error':
          final err = j['error'];
          final msg = err is Map ? '${err['message']}' : '$err';
          throw AiException('Error dari server: $msg');
        default:
          break;
      }
    }
    flush();
  }
}
