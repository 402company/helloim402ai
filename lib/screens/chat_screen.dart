import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../controllers/chat_coordinator.dart';
import '../controllers/chat_controller.dart';
import '../models/models.dart';
import '../services/session_store.dart';
import '../services/settings_store.dart';
import '../services/workspace_service.dart';
import '../widgets/anim.dart';
import '../widgets/message_bubble.dart';

class ChatScreen extends StatefulWidget {
  final SettingsStore settings;
  final SessionStore sessions;
  final WorkspaceService workspace;

  const ChatScreen({
    super.key,
    required this.settings,
    required this.sessions,
    required this.workspace,
  });

  @override
  State<ChatScreen> createState() => ChatScreenState();
}

class ChatScreenState extends State<ChatScreen> {
  ChatController? _ctrl;
  Session? _session;
  int _lastRev = -1;
  bool _stickBottom = true;

  final _textCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _picker = ImagePicker();
  final List<ImgAttach> _pendingImages = [];
  final List<FileAttach> _pendingFiles = [];

  /// Id pesan yang sudah pernah dianimasikan (biar gak animasi ulang tiap rebuild).
  final Set<String> _shownMsgIds = {};

  @override
  void initState() {
    super.initState();
    ChatCoordinator.instance.addListener(_onCoordinator);
    _lastRev = ChatCoordinator.instance.rev;
    _loadSession(ChatCoordinator.instance.active);
    _scrollCtrl.addListener(() {
      final p = _scrollCtrl.position;
      _stickBottom =
          p.pixels >= p.maxScrollExtent - 100 || p.maxScrollExtent == 0;
    });
  }

  void _onCoordinator() {
    final c = ChatCoordinator.instance;
    if (c.rev == _lastRev) return;
    _lastRev = c.rev;
    _loadSession(c.active);
  }

  Future<void> _loadSession(Session? s) async {
    final session = s ?? Session.empty();
    final old = _ctrl;
    if (old != null) old.removeListener(_onCtrl);
    final ctrl = ChatController(
      session: session,
      settings: widget.settings,
      workspace: widget.workspace,
      sessions: widget.sessions,
    );
    ctrl.addListener(_onCtrl);
    old?.dispose();
    if (mounted) {
      setState(() {
        _ctrl = ctrl;
        _session = session;
        _pendingImages.clear();
        _pendingFiles.clear();
      });
      _scrollDown();
    } else {
      ctrl.dispose();
    }
  }

  void _onCtrl() {
    if (!mounted) return;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _stickBottom) _scrollDown();
    });
  }

  void _scrollDown() {
    if (!_scrollCtrl.hasClients) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  void dispose() {
    ChatCoordinator.instance.removeListener(_onCoordinator);
    final c = _ctrl;
    if (c != null) {
      c.removeListener(_onCtrl);
      c.dispose();
    }
    _textCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  // ---------- Kirim ----------

  Future<void> _submit() async {
    final ctrl = _ctrl;
    if (ctrl == null || ctrl.running) return;
    final text = _textCtrl.text;
    final images = List<ImgAttach>.from(_pendingImages);
    final files = List<FileAttach>.from(_pendingFiles);
    if (text.trim().isEmpty && images.isEmpty && files.isEmpty) return;
    _textCtrl.clear();
    _pendingImages.clear();
    _pendingFiles.clear();
    setState(() {});
    _stickBottom = true;
    await ctrl.send(text: text, images: images, files: files);
  }

  // ---------- Lampiran ----------

  static String _detectMime(Uint8List b) {
    if (b.length > 3 && b[0] == 0x89 && b[1] == 0x50) return 'image/png';
    if (b.length > 2 && b[0] == 0xFF && b[1] == 0xD8) return 'image/jpeg';
    if (b.length > 12 && b[0] == 0x52 && b[1] == 0x49 && b[8] == 0x57) {
      return 'image/webp';
    }
    return 'image/jpeg';
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final x = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (x == null) return;
      final bytes = await x.readAsBytes();
      if (bytes.isEmpty) return;
      setState(() {
        _pendingImages.add(
          ImgAttach(data: base64Encode(bytes), mime: _detectMime(bytes)),
        );
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Gagal memilih foto: $e')));
      }
    }
  }

  Future<void> _attachFile() async {
    try {
      final files = await FilePicker.pickFiles(type: FileType.any);
      if (files.isEmpty) return;
      final f = files.first;
      Uint8List? bytes;
      try {
        bytes = await f.readAsBytes();
      } catch (_) {
        bytes = null;
      }
      if (bytes == null || bytes.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Gagal membaca file')));
        }
        return;
      }
      var content = '';
      try {
        content = utf8.decode(bytes, allowMalformed: true);
      } catch (_) {
        content = '';
      }
      if (content.contains('\x00')) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('File biner tidak bisa dilampirkan')),
          );
        }
        return;
      }
      if (content.length > 60000) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'File terlalu besar untuk dilampirkan (maks 60 KB)',
              ),
            ),
          );
        }
        return;
      }
      // Salin juga ke workspace supaya AI bisa mengeditnya.
      String rel = f.name;
      try {
        rel = await widget.workspace.importBytes(f.name, bytes);
      } catch (_) {}
      setState(() {
        _pendingFiles.add(FileAttach(path: rel, content: content));
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Gagal melampir file: $e')));
      }
    }
  }

  Future<void> _showMentionSheet() async {
    final entries = await widget.workspace.list('');
    if (!mounted) return;
    final files = entries.where((e) => !e.isDir).toList();
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: files.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(20),
                child: Text('Workspace masih kosong.'),
              )
            : ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(8),
                children: [
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'Sisip File (@)',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  for (final f in files)
                    ListTile(
                      leading: const Icon(Icons.insert_drive_file_outlined),
                      title: Text(
                        '@${f.relPath}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontFamily: 'monospace',
                        ),
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        final ins = '@${f.relPath} ';
                        final sel = _textCtrl.selection;
                        final start = sel.start < 0
                            ? _textCtrl.text.length
                            : sel.start;
                        final end = sel.end < 0
                            ? _textCtrl.text.length
                            : sel.end;
                        _textCtrl.text = _textCtrl.text.replaceRange(
                          start,
                          end,
                          ins,
                        );
                        _textCtrl.selection = TextSelection.collapsed(
                          offset: start + ins.length,
                        );
                        setState(() {});
                      },
                    ),
                ],
              ),
      ),
    );
  }

  void _showTemplateSheet() {
    final templates = widget.settings.s.templates;
    if (templates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Belum ada template. Tambahkan di Pengaturan.'),
        ),
      );
      return;
    }
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(8),
          children: [
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Template Perintah',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            for (final t in templates)
              ListTile(
                leading: const Icon(Icons.bolt_rounded),
                title: Text(t.title),
                subtitle: Text(
                  t.prompt,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _textCtrl.text = t.prompt;
                  _textCtrl.selection = TextSelection.collapsed(
                    offset: _textCtrl.text.length,
                  );
                  setState(() {});
                },
              ),
          ],
        ),
      ),
    );
  }

  void _showAttachSheet() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Foto dari galeri'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_rounded),
              title: const Text('Ambil foto'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file_rounded),
              title: const Text('Lampirkan file (disalin ke workspace)'),
              onTap: () {
                Navigator.pop(ctx);
                _attachFile();
              },
            ),
            ListTile(
              leading: const Icon(Icons.alternate_email_rounded),
              title: const Text('Sisip file workspace (@)'),
              onTap: () {
                Navigator.pop(ctx);
                _showMentionSheet();
              },
            ),
            ListTile(
              leading: const Icon(Icons.bolt_rounded),
              title: const Text('Template perintah'),
              onTap: () {
                Navigator.pop(ctx);
                _showTemplateSheet();
              },
            ),
          ],
        ),
      ),
    );
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    final ctrl = _ctrl;
    if (ctrl == null || _session == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final planOn = widget.settings.s.planMode;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _session!.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          Tooltip(
            message: planOn
                ? 'Mode Rencana: AKTIF (ketuk untuk matikan, tekan lama untuk reset)'
                : 'Mode Rencana: matikan (ketuk untuk nyalakan)',
            child: IconButton(
              icon: AnimatedScale(
                scale: planOn ? 1.15 : 1.0,
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeOutBack,
                child: Icon(
                  Icons.checklist_rtl_rounded,
                  color: planOn ? Colors.greenAccent : null,
                ),
              ),
              onPressed: () async {
                widget.settings.s.planMode = !planOn;
                await widget.settings.save();
              },
              onLongPress: () {
                ctrl.session.planApproved = false;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Persetujuan rencana direset')),
                );
                setState(() {});
              },
            ),
          ),
          IconButton(
            tooltip: 'Chat baru',
            icon: const Icon(Icons.add_comment_outlined),
            onPressed: () => ChatCoordinator.instance.fresh(),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          _statusBar(ctrl),
          _contextBar(ctrl),
          Expanded(child: _messageList(ctrl)),
          _composer(ctrl),
        ],
      ),
    );
  }

  /// Status kerja AI gaya OpenCode: "● Bekerja" tepat di atas kotak pesan.
  /// Muncul hanya saat AI berjalan / menunggu persetujuan, dengan animasi.
  Widget _statusBar(ChatController ctrl) {
    final scheme = Theme.of(context).colorScheme;
    final waitingApproval = ctrl.session.messages.any(
      (m) => m.role == 'tool' && m.toolStatus == 'pending',
    );
    final active = ctrl.running || waitingApproval;
    if (!active) return const SizedBox.shrink();
    final label = waitingApproval ? 'Menunggu persetujuanmu…' : 'Bekerja';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
      child: Row(
        children: [
          Pulse(
            duration: const Duration(milliseconds: 900),
            minOpacity: 0.35,
            child: Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: waitingApproval ? Colors.orange : Colors.greenAccent,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(width: 8),
          TypingDots(color: scheme.primary, size: 5),
          const Spacer(),
          TextButton.icon(
            onPressed: ctrl.stop,
            icon: const Icon(Icons.stop_rounded, size: 14),
            label: const Text('Berhenti', style: TextStyle(fontSize: 12)),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              foregroundColor: scheme.error,
            ),
          ),
        ],
      ),
    );
  }

  /// Indikator context window: estimasi token sesi vs batas model.
  Widget _contextBar(ChatController ctrl) {
    final msgs = ctrl.session.messages;
    if (msgs.isEmpty) return const SizedBox.shrink();
    var chars = 0;
    for (final m in msgs) {
      chars += m.text.length;
    }
    final est = (chars / 4).round();
    final limit = widget.settings.s.contextLimit;
    if (limit <= 0) return const SizedBox.shrink();
    final pct = (est / limit).clamp(0.0, 1.0);
    final scheme = Theme.of(context).colorScheme;
    final color = pct < 0.5
        ? scheme.primary
        : pct < 0.8
        ? Colors.orange
        : scheme.error;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
      child: Row(
        children: [
          Icon(Icons.memory_rounded, size: 14, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: pct,
                minHeight: 4,
                color: color,
                backgroundColor: color.withValues(alpha: 0.15),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${(pct * 100).round()}%',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: scheme.outline,
            ),
          ),
          if (msgs.length >= 8)
            IconButton(
              tooltip: 'Ringkas sesi',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.compress_rounded, size: 16),
              onPressed: ctrl.running
                  ? null
                  : () async {
                      final messenger = ScaffoldMessenger.of(context);
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text('Meringkas sesi...'),
                          duration: Duration(seconds: 30),
                        ),
                      );
                      await ctrl.summarizeSession();
                      messenger.hideCurrentSnackBar();
                      if (mounted) {
                        messenger.showSnackBar(
                          const SnackBar(content: Text('Sesi diringkas.')),
                        );
                      }
                    },
            ),
        ],
      ),
    );
  }

  Widget _messageList(ChatController ctrl) {
    final messages = ctrl.messages;
    if (messages.isEmpty) {
      return _emptyState();
    }
    final showTyping = ctrl.running && _waitingForReply(messages);
    return ListView.builder(
      controller: _scrollCtrl,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      itemCount: messages.length + (showTyping ? 1 : 0),
      itemBuilder: (context, i) {
        if (i >= messages.length) return _typingRow();
        final m = messages[i];
        var isLast = false;
        if (m.role == 'assistant') {
          var lastIdx = -1;
          for (var k = 0; k < messages.length; k++) {
            if (messages[k].role == 'assistant') lastIdx = k;
          }
          isLast = i == lastIdx;
        }
        // Animasi masuk sekali saja per pesan, dengan jeda berjenjang.
        final fresh = _shownMsgIds.add(m.id);
        return SlideFadeIn(
          animate: fresh,
          delay: Duration(milliseconds: (i > 9 ? 9 : i) * 35),
          child: MessageBubble(
            msg: m,
            ctrl: ctrl,
            isLastAssistant: isLast,
            onRegenerate: () => ctrl.regenerate(),
            onEditUser: (t) => ctrl.editAndResend(m.id, t),
          ),
        );
      },
    );
  }

  /// true kalau belum ada jawaban yang keluar (baru kirim / lagi nunggu token).
  bool _waitingForReply(List<ChatMessage> messages) {
    final last = messages.last;
    return !(last.role == 'assistant' && last.text.isNotEmpty);
  }

  Widget _typingRow() {
    final scheme = Theme.of(context).colorScheme;
    return SlideFadeIn(
      offset: 8,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TypingDots(color: scheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    'AI sedang berpikir…',
                    style: TextStyle(fontSize: 12.5, color: scheme.outline),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState() {
    final suggestions = [
      'Buat project contoh',
      'Jelaskan cara kerja file',
      'Cari bug di kode saya',
    ];
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: SlideFadeIn(
          offset: 18,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Pulse(
                duration: const Duration(milliseconds: 1600),
                minOpacity: 0.7,
                child: Container(
                  width: 78,
                  height: 78,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Theme.of(context).colorScheme.primary,
                        Color.lerp(
                              Theme.of(context).colorScheme.primary,
                              Theme.of(context).colorScheme.tertiary,
                              0.5,
                            ) ??
                            Theme.of(context).colorScheme.primary,
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Theme.of(context).colorScheme.primary
                            .withValues(alpha: 0.35),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.smart_toy_rounded,
                    size: 40,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Tanya apa saja soal coding',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                'AI bisa membaca, menulis, dan mengedit file di workspace kamu.\nAktifkan Mode Rencana (ikon checklist) kalau mau AI bikin rencana dulu.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: Theme.of(context).colorScheme.outline,
                ),
              ),
              const SizedBox(height: 16),
              SlideFadeIn(
                delay: const Duration(milliseconds: 180),
                offset: 10,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final s in suggestions)
                      PressScale(
                        child: ActionChip(
                          label: Text(
                            s,
                            style: const TextStyle(fontSize: 12.5),
                          ),
                          onPressed: () {
                            _textCtrl.text = s;
                            setState(() {});
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Pratinjau lampiran DI DALAM kotak composer (nempel di atas keyboard),
  /// gaya OpenCode — bukan bar terpisah di atas layar chat.
  Widget _composerAttachments() {
    if (_pendingImages.isEmpty && _pendingFiles.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final img in _pendingImages)
            Stack(
              clipBehavior: Clip.none,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(
                    base64Decode(img.data),
                    width: 54,
                    height: 54,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      width: 54,
                      height: 54,
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest,
                      child: const Icon(Icons.image_not_supported_outlined),
                    ),
                  ),
                ),
                Positioned(
                  top: -7,
                  right: -7,
                  child: Material(
                    color: Theme.of(context).colorScheme.error,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => setState(() => _pendingImages.remove(img)),
                      child: const Padding(
                        padding: EdgeInsets.all(3),
                        child: Icon(Icons.close, size: 13, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          for (final f in _pendingFiles)
            Chip(
              avatar: const Icon(Icons.description_rounded, size: 16),
              label: Text(
                f.path,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12),
              ),
              onDeleted: () => setState(() => _pendingFiles.remove(f)),
            ),
        ],
      ),
    );
  }

  Widget _composer(ChatController ctrl) {
    final running = ctrl.running;
    final scheme = Theme.of(context).colorScheme;
    final hasText = _textCtrl.text.trim().isNotEmpty;
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        border: Border(
          top: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
            width: 0.6,
          ),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _composerAttachments(),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Lampiran',
                  style: IconButton.styleFrom(
                    backgroundColor: scheme.surfaceContainerHighest,
                    foregroundColor: scheme.onSurfaceVariant,
                  ),
                  icon: const Icon(Icons.add_rounded, size: 22),
                  onPressed: running ? null : _showAttachSheet,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    controller: _textCtrl,
                    minLines: 1,
                    maxLines: 6,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: 'Tulis pesan untuk AI...',
                      filled: true,
                      fillColor: scheme.surfaceContainerHighest.withValues(
                        alpha: 0.55,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: BorderSide(
                          color: scheme.primary,
                          width: 1.4,
                        ),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 6),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutBack,
                  transitionBuilder: (child, anim) => ScaleTransition(
                    scale: anim,
                    child: FadeTransition(opacity: anim, child: child),
                  ),
                  child: running
                      ? IconButton(
                          key: const ValueKey('stop'),
                          tooltip: 'Berhenti',
                          style: IconButton.styleFrom(
                            backgroundColor: scheme.errorContainer,
                            foregroundColor: scheme.onErrorContainer,
                          ),
                          icon: const Icon(Icons.stop_rounded, size: 20),
                          onPressed: ctrl.stop,
                        )
                      : IconButton(
                          key: const ValueKey('send'),
                          tooltip: 'Kirim',
                          style: IconButton.styleFrom(
                            backgroundColor: hasText
                                ? scheme.primary
                                : scheme.surfaceContainerHighest,
                            foregroundColor: hasText
                                ? scheme.onPrimary
                                : scheme.outline,
                          ),
                          icon: const Icon(Icons.send_rounded, size: 20),
                          onPressed: _submit,
                        ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
