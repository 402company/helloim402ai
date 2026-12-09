import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/models.dart';
import '../services/ai_service.dart';
import '../services/diff.dart';
import '../services/mcp_service.dart';
import '../services/notification_service.dart';
import '../services/protocol.dart';
import '../services/session_store.dart';
import '../services/settings_store.dart';
import '../services/workspace_service.dart';

/// Keputusan user untuk kartu persetujuan.
class ApprovalDecision {
  final bool approve;
  final String? note;

  ApprovalDecision(this.approve, {this.note});
}

/// Pengendali satu sesi chat + loop agent.
class ChatController extends ChangeNotifier {
  final Session session;
  final SettingsStore settings;
  final WorkspaceService workspace;
  final SessionStore sessions;
  final AiService ai = AiService();

  bool running = false;
  bool _stop = false;
  bool _disposed = false;
  http.Client? _client;
  String _memoryText = '';
  DateTime _lastNotify = DateTime.now();
  final Map<String, Completer<ApprovalDecision>> _pending = {};

  ChatController({
    required this.session,
    required this.settings,
    required this.workspace,
    required this.sessions,
  });

  List<ChatMessage> get messages => session.messages;

  bool get includePlan => settings.s.planMode && !session.planApproved;

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  void _throttledNotify() {
    if (_disposed) return;
    final now = DateTime.now();
    if (now.difference(_lastNotify).inMilliseconds >= 80) {
      _lastNotify = now;
      super.notifyListeners();
    }
  }

  // ---------- Aksi user ----------

  Future<void> send({
    String text = '',
    List<ImgAttach> images = const [],
    List<FileAttach> files = const [],
  }) async {
    if (running) return;
    if (text.trim().isEmpty && images.isEmpty && files.isEmpty) return;
    final userMsg = ChatMessage.user(text: text, images: images, files: files);
    session.messages.add(userMsg);
    _updateTitle(userMsg);
    notifyListeners();
    await _run();
  }

  Future<void> regenerate() async {
    if (running) return;
    var i = session.messages.length - 1;
    while (i >= 0 && session.messages[i].role != 'user') {
      i--;
    }
    if (i < 0) return;
    session.messages.removeRange(i + 1, session.messages.length);
    notifyListeners();
    await _run();
  }

  Future<void> editAndResend(String messageId, String newText) async {
    if (running) return;
    final idx = session.messages.indexWhere((m) => m.id == messageId);
    if (idx < 0 || session.messages[idx].role != 'user') return;
    session.messages[idx].text = newText;
    session.messages.removeRange(idx + 1, session.messages.length);
    notifyListeners();
    await _run();
  }

  void stop() {
    _stop = true;
    try {
      _client?.close();
    } catch (_) {}
    _resolveAllPending(false);
    notifyListeners();
  }

  bool isPending(String messageId) => _pending.containsKey(messageId);

  void resolveApproval(String messageId, ApprovalDecision decision) {
    final c = _pending.remove(messageId);
    if (c != null && !c.isCompleted) c.complete(decision);
    notifyListeners();
  }

  // ---------- Loop agent ----------

  Future<bool> _tryFallback(bool alreadyTried) async {
    if (alreadyTried || _stop || _disposed) return false;
    final fb = settings.s.fallbackModel.trim();
    if (fb.isEmpty || fb == settings.s.model) return false;
    settings.s.model = fb;
    await settings.save();
    return true;
  }

  /// Ringkas bagian awal sesi: pesan lama diganti satu pesan ringkasan,
  /// 6 pesan terakhir dipertahankan. Dipakai saat context hampir penuh.
  Future<void> summarizeSession() async {
    if (running || session.messages.length < 8) return;
    final keep = session.messages.sublist(session.messages.length - 6);
    final older = session.messages.sublist(0, session.messages.length - 6);
    var transcript = older.map((m) => '[${m.role}] ${m.text}').join('\n');
    if (transcript.length > 24000) {
      transcript = transcript.substring(0, 24000);
    }
    final client = http.Client();
    final buf = StringBuffer();
    try {
      final mode = apiModeFromString(settings.s.apiMode);
      final promptMsg = ChatMessage.user(
        text:
            'Ringkas percakapan berikut menjadi catatan padat (fakta penting, keputusan, nama file, tugas yang belum selesai) dalam Bahasa Indonesia:\n\n$transcript',
      );
      final msgs = mode == ApiMode.anthropic
          ? buildAnthropicMessages([promptMsg])
          : buildOpenAiMessages([promptMsg], _systemPrompt());
      await ai.streamChat(
        settings: settings.s,
        system: 'Kamu peringkasm percakapan yang akurat dan padat.',
        messages: msgs,
        tools: const [],
        client: client,
        sink: ToolEventSink(
          onText: buf.write,
          onToolDone: (_) {},
          onUsage: (_) {},
        ),
      );
    } finally {
      try {
        client.close();
      } catch (_) {}
    }
    final summary = buf.toString().trim();
    if (summary.isEmpty) return;
    final summaryMsg = ChatMessage.assistant()
      ..text = '📝 Ringkasan sesi (otomatis):\n\n$summary';
    session.messages
      ..clear()
      ..add(summaryMsg)
      ..addAll(keep);
    session.updatedAt = DateTime.now();
    await sessions.save(session);
    notifyListeners();
  }

  Future<void> _run({bool fallbackRetry = false}) async {
    running = true;
    _stop = false;
    // Memori permanen ala Hermes: file memory/agent-memory.md dibaca
    // tiap run dan ditempel ke system prompt.
    try {
      _memoryText = await workspace.read(
        'memory/agent-memory.md',
        maxChars: 8000,
      );
    } catch (_) {
      _memoryText = '';
    }
    notifyListeners();
    try {
      var steps = 0;
      while (true) {
        if (_stop) break;
        if (++steps > settings.s.maxSteps) {
          session.messages.add(
            ChatMessage.error(
              'Mencapai batas maksimum langkah (${settings.s.maxSteps}). Ubah di Pengaturan > Maks langkah jika perlu.',
            ),
          );
          break;
        }

        final client = http.Client();
        _client = client;
        try {
          final assistant = ChatMessage.assistant();
          session.messages.add(assistant);
          notifyListeners();

          final mode = apiModeFromString(settings.s.apiMode);
          final system = _systemPrompt();
          final reqMessages = mode == ApiMode.anthropic
              ? buildAnthropicMessages(session.messages)
              : buildOpenAiMessages(session.messages, system);
          var tools = buildTools(settings.s, includePlan: includePlan);
          // MCP (opsional): tambahkan tool eksternal dari server user.
          if (settings.s.mcpUrl.trim().isNotEmpty) {
            try {
              final mcpTools = await McpService(settings.s.mcpUrl.trim())
                  .fetchToolSchemas(settings.s.apiMode);
              tools = [...tools, ...mcpTools];
            } catch (_) {
              // Server MCP tidak wajib; gagal ambil skema -> lanjut tanpa MCP.
            }
          }

          // Retry otomatis 2x untuk error sesaat (socket/server sibuk),
          // HANYA kalau belum ada teks/tool yang keluar (biar tidak dobel).
          var attempt = 0;
          while (true) {
            try {
              await ai.streamChat(
                settings: settings.s,
                system: system,
                messages: reqMessages,
                tools: tools,
                client: client,
                sink: ToolEventSink(
                  onText: (t) {
                    if (_stop || _disposed) return;
                    assistant.text += t;
                    _throttledNotify();
                  },
                  onToolDone: (p) {
                    assistant.proposals.add(p);
                    notifyListeners();
                  },
                  onUsage: (u) {
                    assistant.usage = u;
                    notifyListeners();
                  },
                ),
              );
              break;
            } catch (e) {
              attempt++;
              if (_stop ||
                  attempt >= 3 ||
                  assistant.text.isNotEmpty ||
                  assistant.proposals.isNotEmpty) {
                rethrow;
              }
              await Future<void>.delayed(Duration(seconds: attempt));
            }
          }

          if (_stop) break;
          if (assistant.proposals.isEmpty) break;

          final props = List<ToolProposal>.from(assistant.proposals);
          bool isReadOnly(ToolProposal p) =>
              p.name == 'list_files' ||
              p.name == 'read_file' ||
              p.name == 'search_files' ||
              p.name == 'find_files' ||
              p.name == 'delegate_task';
          // Pekerja paralel ringan: semua tool baca dijalankan sekaligus,
          // sisanya (tulis/edit/hapus/rencana) tetap berurutan + approval.
          await Future.wait(props.where(isReadOnly).map(_handleTool));
          if (_stop) break;
          for (final p in props.where((p) => !isReadOnly(p))) {
            if (_stop) break;
            await _handleTool(p);
          }
        } finally {
          try {
            client.close();
          } catch (_) {}
          if (identical(_client, client)) _client = null;
        }
      }
    } on AiException catch (e) {
      if (await _tryFallback(fallbackRetry)) {
        await _run(fallbackRetry: true);
        return;
      }
      settings.addLog(e.message);
      await settings.save();
      if (!_stop && !_disposed) {
        session.messages.add(ChatMessage.error(e.message));
      }
    } catch (e) {
      if (await _tryFallback(fallbackRetry)) {
        await _run(fallbackRetry: true);
        return;
      }
      settings.addLog('$e');
      await settings.save();
      if (!_stop && !_disposed) {
        session.messages.add(ChatMessage.error('Terjadi kesalahan: $e'));
      }
    } finally {
      _resolveAllPending(false);
      SessionStore.sanitize(session);
      running = false;
      session.updatedAt = DateTime.now();
      await sessions.save(session);
      notifyListeners();
      if (!fallbackRetry && !_disposed) {
        unawaited(NotificationService.instance.showDone());
      }
    }
  }

  String _systemPrompt() {
    final buf = StringBuffer(settings.s.effectiveSystemPrompt);
    buf.writeln();
    buf.writeln();
    buf.writeln(
      'Workspace: all file paths are relative to this app\'s workspace root. Use the provided tools to read and modify files.',
    );
    if (_memoryText.trim().isNotEmpty) {
      buf.writeln(
        '\nMEMORI AGENT (catatan permanen user, selalu dipakai):\n$_memoryText',
      );
      buf.writeln(
        'File memori ada di memory/agent-memory.md. Kalau user bilang "ingat ini" / "jangan lupa", perbarui file itu pakai write_file/edit_file (Mode Agent), atau beri tahu user isi yang harus ditulis.',
      );
    }
    if (settings.s.creatorMode) {
      buf.writeln(
        'MODE KREATOR: fokus konten (animasi AI & clipper). Tools file hanya untuk output kreator (folder kreator/): script, prompt, SRT, catatan clip. Jangan edit file kode proyek kecuali diminta eksplisit.',
      );
    }
    if (settings.s.planMode && !session.planApproved) {
      buf.writeln(
        'PLAN MODE ACTIVE: before any file modification you MUST first call propose_plan with a clear step-by-step plan and wait for user approval. Do not call write_file, edit_file or delete_file before the plan is approved.',
      );
    } else if (session.planApproved) {
      buf.writeln(
        'An approved plan exists for this session. Follow it step by step using the tools.',
      );
    }
    return buf.toString();
  }

  // ---------- Penanganan tool ----------

  Future<void> _handleTool(ToolProposal p) async {
    final args = _parseArgs(p.args);
    final name = p.name;
    final isPlan = name == 'propose_plan';
    final readOnly =
        name == 'list_files' ||
        name == 'read_file' ||
        name == 'search_files' ||
        name == 'find_files' ||
        name == 'delegate_task';

    final msg = ChatMessage.toolResult(
      toolCallId: p.id,
      toolName: name,
      argsJson: _prettyArgs(p.args),
    );

    // Siapkan diff untuk write_file / edit_file supaya user melihat perubahan.
    String? targetPath;
    String? newContent;
    if (name == 'write_file') {
      targetPath = '${args['path'] ?? ''}';
      newContent = '${args['content'] ?? ''}';
    } else if (name == 'edit_file') {
      targetPath = '${args['path'] ?? ''}';
      try {
        if (await workspace.exists(targetPath)) {
          final oldContent = await workspace.read(
            targetPath,
            maxChars: 1000000,
          );
          final oldT = '${args['old_text'] ?? ''}';
          final newT = '${args['new_text'] ?? ''}';
          if (oldT.isNotEmpty && oldContent.contains(oldT)) {
            newContent = oldContent.replaceAll(oldT, newT);
          }
        }
      } catch (_) {}
    }

    if (isPlan) {
      final rawSteps = args['steps'];
      final steps = rawSteps is List
          ? rawSteps.map((e) => '$e').toList()
          : <String>[];
      msg.plan = PlanData(steps: steps, status: 'pending');
    } else if (newContent != null && targetPath != null) {
      try {
        final oldContent = await workspace.exists(targetPath)
            ? await workspace.read(targetPath, maxChars: 1000000)
            : '';
        final d = computeDiff(oldContent, newContent);
        if (!d.tooBig) msg.diff = d.lines;
      } catch (_) {}
    }

    session.messages.add(msg);
    notifyListeners();

    // Minta persetujuan user untuk aksi berubah / rencana.
    if (isPlan || (!readOnly && !settings.s.autoApprove)) {
      msg.toolStatus = 'pending';
      notifyListeners();
      final decision = await _awaitDecision(msg.id);

      if (!decision.approve) {
        msg.toolStatus = 'rejected';
        if (isPlan) {
          msg.plan?.status = 'rejected';
          msg.text = decision.note == 'regenerate'
              ? 'User meminta rencana baru. Susun ulang rencana dengan propose_plan.'
              : 'User menolak rencana. Jangan eksekusi apapun; tanyakan ke user apa yang ingin diubah.';
        } else {
          msg.text =
              'Ditolak oleh user. Jangan ulangi aksi ini tanpa izin baru.';
        }
        notifyListeners();
        return;
      }

      if (isPlan) {
        if (decision.note != null && decision.note!.trim().isNotEmpty) {
          msg.toolStatus = 'done';
          msg.plan?.status = 'revised';
          msg.plan?.revised = decision.note;
          msg.text =
              'User merevisi rencana berikut lalu menyetujuinya:\n\n${decision.note}\n\nJalankan rencana revisi ini langkah demi langkah.';
        } else {
          msg.toolStatus = 'done';
          msg.plan?.status = 'approved';
          msg.text = 'Rencana disetujui user. Jalankan rencana langkah demi langkah dengan tools.';
        }
        session.planApproved = true;
        notifyListeners();
        return;
      }
    }

    // Eksekusi
    try {
      final result = await _execute(name, args);
      msg.toolStatus = 'done';
      msg.text = result;
    } catch (e) {
      msg.toolStatus = 'error';
      msg.text = 'ERROR: $e';
    }
    notifyListeners();
  }

  /// Sub-agent ala Hermes: satu panggilan model fokus tanpa tool file,
  /// hasilnya dikembalikan ke agent utama sebagai teks tool.
  Future<String> _delegateTask(Map<String, dynamic> args) async {
    final task = '${args['task'] ?? ''}'.trim();
    if (task.isEmpty) return 'ERROR: task sub-agent kosong';
    final context = '${args['context'] ?? ''}'.trim();
    final client = http.Client();
    final buf = StringBuffer();
    try {
      final promptMsg = ChatMessage.user(
        text: context.isEmpty ? task : 'Konteks:\n$context\n\nTugas:\n$task',
      );
      final mode = apiModeFromString(settings.s.apiMode);
      final msgs = mode == ApiMode.anthropic
          ? buildAnthropicMessages([promptMsg])
          : buildOpenAiMessages(
              [promptMsg],
              'You are a focused sub-agent. Complete the delegated task '
              'directly and concisely. Output only the result for the '
              'main agent, no meta commentary.',
            );
      await ai.streamChat(
        settings: settings.s,
        system:
            'You are a focused sub-agent. Complete the delegated task '
            'directly and concisely. Output only the result for the main '
            'agent, no meta commentary.',
        messages: msgs,
        tools: const [],
        client: client,
        sink: ToolEventSink(
          onText: buf.write,
          onToolDone: (_) {},
          onUsage: (_) {},
        ),
      );
    } finally {
      try {
        client.close();
      } catch (_) {}
    }
    final out = buf.toString().trim();
    if (out.isEmpty) return 'ERROR: sub-agent tidak menghasilkan jawaban';
    final clipped = out.length > 12000 ? out.substring(0, 12000) : out;
    return 'Hasil sub-agent:\n$clipped';
  }

  Future<String> _execute(String name, Map<String, dynamic> args) async {
    if (name.startsWith('mcp__')) {
      final url = settings.s.mcpUrl.trim();
      if (url.isEmpty) return 'ERROR: URL MCP belum diisi di Pengaturan.';
      return await McpService(url).callTool(name.substring(5), args);
    }
    switch (name) {
      case 'list_files':
        final path = '${args['path'] ?? ''}';
        final entries = await workspace.list(path);
        if (entries.isEmpty) return '(folder kosong)';
        final buf = StringBuffer();
        for (final e in entries.take(200)) {
          if (e.isDir) {
            buf.writeln('📁 ${e.relPath}/');
          } else {
            buf.writeln('📄 ${e.relPath}  (${_fmtSize(e.size)})');
          }
        }
        if (entries.length > 200) {
          buf.writeln('... total ${entries.length} entri');
        }
        return buf.toString();
      case 'read_file':
        return await workspace.read('${args['path'] ?? ''}');
      case 'write_file':
        final path = '${args['path'] ?? ''}';
        final content = '${args['content'] ?? ''}';
        await workspace.write(path, content);
        return 'OK: file ditulis ($path, ${content.length} karakter)';
      case 'edit_file':
        final path = '${args['path'] ?? ''}';
        final count = await workspace.edit(
          path,
          '${args['old_text'] ?? ''}',
          '${args['new_text'] ?? ''}',
        );
        return 'OK: teks diganti di $path ($count kemunculan)';
      case 'delete_file':
        final path = '${args['path'] ?? ''}';
        await workspace.delete(path);
        return 'OK: dihapus $path';
      case 'create_folder':
        final path = '${args['path'] ?? ''}';
        await workspace.mkdir(path);
        return 'OK: folder dibuat $path';
      case 'search_files':
        final query = '${args['query'] ?? ''}';
        final path = args['path'] == null ? null : '${args['path']}';
        final regex = args['regex'] == true;
        final hits = await workspace.search(query, path: path, regex: regex);
        if (hits.isEmpty) return 'Tidak ada hasil untuk: $query';
        return hits.join('\n');
      case 'delegate_task':
        return await _delegateTask(args);
      case 'find_files':
        final pattern = '${args['pattern'] ?? ''}';
        final hits = await workspace.find(pattern);
        if (hits.isEmpty) return 'Tidak ada file cocok dengan: $pattern';
        return hits.join('\n');
      default:
        return 'ERROR: tool tidak dikenal: $name';
    }
  }

  Future<ApprovalDecision> _awaitDecision(String messageId) {
    final c = Completer<ApprovalDecision>();
    _pending[messageId] = c;
    notifyListeners();
    return c.future;
  }

  void _resolveAllPending(bool approve) {
    for (final c in _pending.values) {
      if (!c.isCompleted) c.complete(ApprovalDecision(approve));
    }
    _pending.clear();
  }

  void _updateTitle(ChatMessage m) {
    final isDefault = session.title.isEmpty || session.title == 'Chat baru';
    if (!isDefault) return;
    var t = m.text.trim();
    if (t.isEmpty && m.files.isNotEmpty) t = m.files.first.path;
    if (t.isEmpty && m.images.isNotEmpty) t = 'Kirim gambar';
    if (t.isEmpty) return;
    t = t.replaceAll('\n', ' ');
    session.title = t.length > 40 ? '${t.substring(0, 40)}…' : t;
  }

  static Map<String, dynamic> _parseArgs(String raw) {
    if (raw.trim().isEmpty) return <String, dynamic>{};
    try {
      final j = jsonDecode(raw);
      if (j is Map<String, dynamic>) return j;
      if (j is Map) return Map<String, dynamic>.from(j);
    } catch (_) {}
    return <String, dynamic>{};
  }

  static String _prettyArgs(String raw) {
    try {
      final j = jsonDecode(raw.isEmpty ? '{}' : raw);
      const encoder = JsonEncoder.withIndent('  ');
      final s = encoder.convert(j);
      return s.length > 800 ? '${s.substring(0, 800)}…' : s;
    } catch (_) {
      return raw.length > 800 ? '${raw.substring(0, 800)}…' : raw;
    }
  }

  static String _fmtSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  void dispose() {
    _disposed = true;
    _stop = true;
    try {
      _client?.close();
    } catch (_) {}
    _resolveAllPending(false);
    super.dispose();
  }
}
