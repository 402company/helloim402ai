import 'dart:io';

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/ai_service.dart';
import '../services/session_store.dart';
import '../services/settings_store.dart';

/// Layar pengaturan lengkap: koneksi API, perilaku AI, template, log.
class SettingsScreen extends StatefulWidget {
  final SettingsStore settings;
  final SessionStore sessions;

  const SettingsScreen({
    super.key,
    required this.settings,
    required this.sessions,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _ai = AiService();
  bool _fetchingModels = false;
  bool _testing = false;
  bool _scanning = false;
  bool _obscureKey = true;
  List<String> _fetchedModels = [];

  static const _themeColors = <(String, int)>[
    ('Biru', 0xFF4F7CFF),
    ('Ungu', 0xFF7C4DFF),
    ('Hijau', 0xFF00A878),
    ('Oren', 0xFFFF7A1A),
    ('Pink', 0xFFE91E63),
    ('Teal', 0xFF00B4A2),
  ];

  Future<void> _testConnection() async {
    if (s.baseUrl.trim().isEmpty) {
      _toast('Isi Base URL dulu');
      return;
    }
    setState(() => _testing = true);
    final sw = Stopwatch()..start();
    try {
      final models = await _ai.fetchModels(s);
      sw.stop();
      _toast(
        'Terhubung dalam ${sw.elapsedMilliseconds} ms · ${models.length} model ditemukan',
      );
    } catch (e) {
      sw.stop();
      widget.settings.addLog('Tes koneksi: $e');
      await widget.settings.save();
      _toast('Gagal terhubung (${sw.elapsedMilliseconds} ms): $e');
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<bool> _portOpen(String host, int port) async {
    Socket? sock;
    try {
      sock = await Socket.connect(
        host,
        port,
        timeout: const Duration(milliseconds: 250),
      );
      return true;
    } catch (_) {
      return false;
    } finally {
      sock?.destroy();
    }
  }

  /// Scan jaringan WiFi yang sama untuk 9router (port 20128) / Ollama (11434).
  Future<void> _scanLocal() async {
    setState(() => _scanning = true);
    try {
      var base = '';
      for (final iface in await NetworkInterface.list(
        includeLoopback: false,
        type: InternetAddressType.IPv4,
      )) {
        for (final addr in iface.addresses) {
          final ip = addr.address;
          final isPrivate =
              ip.startsWith('192.168.') ||
              ip.startsWith('10.') ||
              RegExp(r'^172\.(1[6-9]|2\d|3[01])\.').hasMatch(ip);
          if (!isPrivate) continue;
          final parts = ip.split('.');
          if (parts.length == 4) {
            base = '${parts[0]}.${parts[1]}.${parts[2]}';
            break;
          }
        }
        if (base.isNotEmpty) break;
      }
      if (base.isEmpty) {
        _toast('Tidak menemukan IP WiFi lokal. Sambungkan WiFi dulu.');
        return;
      }
      String? found;
      outer:
      for (final port in [20128, 11434]) {
        for (var start = 1; start < 255; start += 64) {
          final end = start + 64 > 255 ? 255 : start + 64;
          final chunk = [for (var i = start; i < end; i++) '$base.$i'];
          final results = await Future.wait(
            chunk.map((h) => _portOpen(h, port)),
          );
          for (var i = 0; i < results.length; i++) {
            if (results[i]) {
              found = '${chunk[i]}:$port';
              break outer;
            }
          }
        }
      }
      if (found == null) {
        _toast(
          'Tidak ketemu di WiFi ini (port 20128/11434). Pastikan 9Router jalan dan bind 0.0.0.0.',
        );
        return;
      }
      s.baseUrl = 'http://$found/v1';
      s.activeProfile = -1;
      await widget.settings.save();
      if (mounted) setState(() {});
      _toast('Ketemu di $found — Base URL sudah diisi. Tinggal Ambil Model.');
    } catch (e) {
      _toast('Scan gagal: $e');
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _addProfile() async {
    final ctrl = TextEditingController(text: 'Profil ${s.profiles.length + 1}');
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Profil Baru'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Nama profil (disimpan dari isi koneksi saat ini)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    s.profiles.add(
      ProviderProfile(
        name: name,
        baseUrl: s.baseUrl,
        apiKey: s.apiKey,
        model: s.model,
        apiMode: s.apiMode,
      ),
    );
    s.applyProfile(s.profiles.length - 1);
    await widget.settings.save();
    if (mounted) setState(() {});
    _toast('Profil "$name" disimpan & diaktifkan.');
  }

  Future<void> _setPin() async {
    final ctrl = TextEditingController();
    final pin = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('PIN Kunci App'),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'PIN baru (kosongkan = tanpa kunci)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (pin == null) return;
    s.appPin = pin;
    await widget.settings.save();
    if (mounted) setState(() {});
    _toast(pin.isEmpty ? 'Kunci app dimatikan.' : 'PIN disimpan.');
  }

  AppSettings get s => widget.settings.s;

  void _toast(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _fetchModels() async {
    if (s.baseUrl.trim().isEmpty) {
      _toast('Isi Base URL dulu');
      return;
    }
    setState(() => _fetchingModels = true);
    try {
      final models = await _ai.fetchModels(s);
      setState(() {
        _fetchedModels = models;
        _fetchingModels = false;
      });
      await _showModelPicker(models);
    } catch (e) {
      setState(() => _fetchingModels = false);
      widget.settings.addLog('Fetch model: $e');
      await widget.settings.save();
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Gagal Mengambil Model'),
            content: Text('$e'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Tutup'),
              ),
            ],
          ),
        );
      }
    }
  }

  Future<void> _showModelPicker(List<String> models) async {
    if (!mounted) return;
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pilih Model'),
        content: SizedBox(
          width: double.maxFinite,
          height: 380,
          child: ListView.builder(
            itemCount: models.length,
            itemBuilder: (c, i) {
              final m = models[i];
              return RadioListTile<String>(
                dense: true,
                value: m,
                groupValue: s.model,
                title: Text(
                  m,
                  style: const TextStyle(fontSize: 13, fontFamily: 'monospace'),
                ),
                onChanged: (v) => Navigator.pop(ctx, v),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
        ],
      ),
    );
    if (selected != null) {
      s.model = selected;
      await widget.settings.save();
    }
  }

  Future<void> _addTemplate([TemplateItem? existing]) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final promptCtrl = TextEditingController(text: existing?.prompt ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Template Baru' : 'Edit Template'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(
                  hintText: 'Nama (mis: Buat API)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: promptCtrl,
                maxLines: 4,
                minLines: 2,
                decoration: const InputDecoration(
                  hintText: 'Teks perintah yang dikirim ke AI...',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final title = titleCtrl.text.trim();
      final prompt = promptCtrl.text.trim();
      if (title.isEmpty || prompt.isEmpty) return;
      setState(() {
        if (existing != null) {
          existing.title = title;
          existing.prompt = prompt;
        } else {
          s.templates.add(TemplateItem(title: title, prompt: prompt));
        }
      });
      await widget.settings.save();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pengaturan', style: TextStyle(fontSize: 16)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _section('Koneksi API'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    value: s.apiMode,
                    decoration: const InputDecoration(labelText: 'Tipe API'),
                    items: const [
                      DropdownMenuItem(
                        value: 'openai',
                        child: Text('OpenAI-compatible'),
                      ),
                      DropdownMenuItem(
                        value: 'anthropic',
                        child: Text('Anthropic'),
                      ),
                    ],
                    onChanged: (v) {
                      s.apiMode = v ?? 'openai';
                      widget.settings.save();
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: TextEditingController(text: s.baseUrl)
                      ..selection = TextSelection.collapsed(
                        offset: s.baseUrl.length,
                      ),
                    decoration: const InputDecoration(
                      labelText: 'Base URL',
                      hintText: 'https://api.deepseek.com',
                    ),
                    keyboardType: TextInputType.url,
                    onChanged: (v) => s.baseUrl = v.trim(),
                    onEditingComplete: () => widget.settings.save(),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: TextEditingController(text: s.apiKey)
                      ..selection = TextSelection.collapsed(
                        offset: s.apiKey.length,
                      ),
                    obscureText: _obscureKey,
                    decoration: InputDecoration(
                      labelText: 'API Key',
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscureKey
                              ? Icons.visibility_rounded
                              : Icons.visibility_off_rounded,
                        ),
                        onPressed: () =>
                            setState(() => _obscureKey = !_obscureKey),
                      ),
                    ),
                    onChanged: (v) => s.apiKey = v.trim(),
                    onEditingComplete: () => widget.settings.save(),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _fetchingModels ? null : _fetchModels,
                          icon: _fetchingModels
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.cloud_download_rounded,
                                  size: 17,
                                ),
                          label: const Text('Ambil Daftar Model'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: TextEditingController(text: s.model)
                      ..selection = TextSelection.collapsed(
                        offset: s.model.length,
                      ),
                    decoration: const InputDecoration(
                      labelText: 'Model',
                      hintText: 'mis: deepseek-chat',
                    ),
                    onChanged: (v) => s.model = v.trim(),
                    onEditingComplete: () => widget.settings.save(),
                  ),
                  if (_fetchedModels.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        '${_fetchedModels.length} model tersedia di server',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Theme.of(context).colorScheme.outline,
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _testing ? null : _testConnection,
                          icon: _testing
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.speed_rounded, size: 17),
                          label: const Text('Tes Koneksi'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _scanning ? null : _scanLocal,
                          icon: _scanning
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.radar_rounded, size: 17),
                          label: const Text('Scan 9Router'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: TextEditingController(text: s.fallbackModel)
                      ..selection = TextSelection.collapsed(
                        offset: s.fallbackModel.length,
                      ),
                    decoration: const InputDecoration(
                      labelText: 'Model cadangan (fallback, opsional)',
                      hintText:
                          'mis: gpt-4o-mini — dipakai kalau model utama error',
                    ),
                    onChanged: (v) => s.fallbackModel = v.trim(),
                    onEditingComplete: () => widget.settings.save(),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: TextEditingController(
                            text: s.priceInputPer1M == 0
                                ? ''
                                : '${s.priceInputPer1M}',
                          ),
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Harga input Rp/1M token',
                          ),
                          onChanged: (v) {
                            s.priceInputPer1M =
                                double.tryParse(v.replaceAll(',', '.')) ?? 0;
                          },
                          onEditingComplete: () => widget.settings.save(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: TextEditingController(
                            text: s.priceOutputPer1M == 0
                                ? ''
                                : '${s.priceOutputPer1M}',
                          ),
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Harga output Rp/1M token',
                          ),
                          onChanged: (v) {
                            s.priceOutputPer1M =
                                double.tryParse(v.replaceAll(',', '.')) ?? 0;
                          },
                          onEditingComplete: () => widget.settings.save(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: TextEditingController(text: s.mcpUrl)
                      ..selection = TextSelection.collapsed(
                        offset: s.mcpUrl.length,
                      ),
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'MCP Server URL (opsional)',
                      hintText:
                          'http://localhost:3000/mcp — tool eksternal via MCP',
                    ),
                    onChanged: (v) => s.mcpUrl = v.trim(),
                    onEditingComplete: () => widget.settings.save(),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Profil Provider',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<int>(
                    value:
                        s.activeProfile >= -1 &&
                            s.activeProfile < s.profiles.length
                        ? s.activeProfile
                        : -1,
                    decoration: const InputDecoration(
                      labelText: 'Profil aktif',
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: -1,
                        child: Text('Tanpa profil (manual)'),
                      ),
                      for (var i = 0; i < s.profiles.length; i++)
                        DropdownMenuItem(
                          value: i,
                          child: Text(
                            s.profiles[i].name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) async {
                      if (v == null) return;
                      if (v >= 0) s.applyProfile(v);
                      await widget.settings.save();
                      if (mounted) setState(() {});
                    },
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: s.activeProfile < 0
                            ? null
                            : () async {
                                s.saveToActiveProfile();
                                await widget.settings.save();
                                _toast('Profil aktif diperbarui.');
                              },
                        icon: const Icon(Icons.save_rounded, size: 16),
                        label: const Text('Simpan ke Profil'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _addProfile,
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text('Profil Baru'),
                      ),
                      OutlinedButton.icon(
                        onPressed: s.activeProfile < 0
                            ? null
                            : () async {
                                final removed = s.profiles.removeAt(
                                  s.activeProfile,
                                );
                                s.activeProfile = -1;
                                await widget.settings.save();
                                if (mounted) setState(() {});
                                _toast('Profil "${removed.name}" dihapus.');
                              },
                        icon: const Icon(Icons.delete_outline, size: 16),
                        label: const Text('Hapus Profil'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          _section('Perilaku AI'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: TextEditingController(text: s.systemPrompt)
                      ..selection = TextSelection.collapsed(
                        offset: s.systemPrompt.length,
                      ),
                    maxLines: 6,
                    minLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'System Prompt (kamu atur sendiri)',
                      hintText: 'Instruksi tambahan untuk AI...',
                    ),
                    onChanged: (v) => s.systemPrompt = v,
                    onEditingComplete: () => widget.settings.save(),
                  ),
                  const SizedBox(height: 6),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Tanpa Batasan',
                      style: TextStyle(fontSize: 14),
                    ),
                    subtitle: const Text(
                      'ON = prompt default aplikasi DIMATIKAN, AI hanya nurut system prompt milikmu (tanpa instruksi tambahan apa pun dari app).',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    value: s.unrestricted,
                    onChanged: (v) {
                      s.unrestricted = v;
                      widget.settings.save();
                    },
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Temperature: ${s.temperature.toStringAsFixed(2)}',
                    ),
                    subtitle: Slider(
                      value: s.temperature.clamp(0.0, 2.0),
                      min: 0,
                      max: 2,
                      divisions: 40,
                      onChanged: (v) {
                        s.temperature = v;
                        setState(() {});
                      },
                      onChangeEnd: (_) => widget.settings.save(),
                    ),
                  ),
                  TextField(
                    controller: TextEditingController(text: '${s.maxTokens}'),
                    decoration: const InputDecoration(
                      labelText: 'Max Tokens (panjang jawaban)',
                    ),
                    keyboardType: TextInputType.number,
                    onChanged: (v) {
                      final n = int.tryParse(v.trim());
                      if (n != null && n > 0) s.maxTokens = n;
                    },
                    onEditingComplete: () => widget.settings.save(),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    value: s.contextLimit,
                    decoration: const InputDecoration(
                      labelText: 'Batas context window (estimasi)',
                      helperText: 'Dipakai untuk batang context di chat. Sesuaikan dengan batas modelmu.',
                    ),
                    items: const [
                      DropdownMenuItem(value: 32000, child: Text('32k token')),
                      DropdownMenuItem(value: 64000, child: Text('64k token')),
                      DropdownMenuItem(
                        value: 128000,
                        child: Text('128k token'),
                      ),
                      DropdownMenuItem(
                        value: 200000,
                        child: Text('200k token'),
                      ),
                      DropdownMenuItem(value: 1000000, child: Text('1M token')),
                    ],
                    onChanged: (v) async {
                      if (v == null) return;
                      s.contextLimit = v;
                      await widget.settings.save();
                      if (mounted) setState(() {});
                    },
                  ),
                  const SizedBox(height: 10),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Maks langkah agent: ${s.maxSteps}'),
                    subtitle: Slider(
                      value: s.maxSteps.toDouble().clamp(1, 50),
                      min: 1,
                      max: 50,
                      divisions: 49,
                      onChanged: (v) {
                        s.maxSteps = v.round();
                        setState(() {});
                      },
                      onChangeEnd: (_) => widget.settings.save(),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Auto-approve edit file',
                      style: TextStyle(fontSize: 14),
                    ),
                    subtitle: const Text(
                      'ON = AI mengubah file tanpa minta izin dulu. OFF = selalu ada kartu persetujuan + diff.',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    value: s.autoApprove,
                    onChanged: (v) {
                      s.autoApprove = v;
                      widget.settings.save();
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Mode Rencana (default)',
                      style: TextStyle(fontSize: 14),
                    ),
                    subtitle: const Text(
                      'ON = setiap chat baru, AI wajib menyusun rencana dulu dan menunggu persetujuanmu sebelum menyentuh file.',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    value: s.planMode,
                    onChanged: (v) {
                      s.planMode = v;
                      widget.settings.save();
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Mode Kreator (default)',
                      style: TextStyle(fontSize: 14),
                    ),
                    subtitle: const Text(
                      'ON = chat langsung mode kreator (animasi AI + clipper): prompt sutradara dan tools file terbatas ke output kreator. Bisa diganti kapan saja dari sakelar Agent/Kreator di layar chat.',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    value: s.creatorMode,
                    onChanged: (v) {
                      s.creatorMode = v;
                      widget.settings.save();
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Tema gelap',
                      style: TextStyle(fontSize: 14),
                    ),
                    value: s.darkMode,
                    onChanged: (v) {
                      s.darkMode = v;
                      widget.settings.save();
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          _section('Tampilan & Kunci'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Warna tema',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (name, argb) in _themeColors)
                        ChoiceChip(
                          avatar: CircleAvatar(
                            radius: 8,
                            backgroundColor: Color(argb),
                          ),
                          label: Text(name),
                          selected: s.themeSeed == argb,
                          onSelected: (_) async {
                            s.themeSeed = argb;
                            await widget.settings.save();
                            if (mounted) setState(() {});
                          },
                        ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'AMOLED (hitam pekat)',
                      style: TextStyle(fontSize: 14),
                    ),
                    subtitle: const Text(
                      'Mode gelap jadi hitam murni — hemat baterai di layar AMOLED.',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    value: s.amoled,
                    onChanged: (v) async {
                      s.amoled = v;
                      await widget.settings.save();
                      if (mounted) setState(() {});
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Ukuran teks: ${s.chatFontScale.toStringAsFixed(2)}x',
                    ),
                    subtitle: Slider(
                      value: s.chatFontScale.clamp(0.8, 1.5),
                      min: 0.8,
                      max: 1.5,
                      divisions: 14,
                      onChanged: (v) {
                        s.chatFontScale = v;
                        setState(() {});
                      },
                      onChangeEnd: (_) => widget.settings.save(),
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.lock_rounded),
                    title: const Text('Kunci aplikasi (PIN)'),
                    subtitle: Text(
                      s.appPin.isEmpty
                          ? 'Belum aktif — ketuk untuk pasang PIN'
                          : 'Aktif — ketuk untuk ubah / hapus PIN',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _setPin,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          _section('Statistik Token'),
          _statsCard(),
          const SizedBox(height: 14),

          _section('Model Tambahan (Kreator)'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  TextField(
                    controller: TextEditingController(text: s.sttModel)
                      ..selection = TextSelection.collapsed(
                        offset: s.sttModel.length,
                      ),
                    decoration: const InputDecoration(
                      labelText: 'Model transkrip video (Whisper)',
                      hintText: 'whisper-1',
                    ),
                    onChanged: (v) => s.sttModel = v.trim(),
                    onEditingComplete: () => widget.settings.save(),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: TextEditingController(text: s.imageModel)
                      ..selection = TextSelection.collapsed(
                        offset: s.imageModel.length,
                      ),
                    decoration: const InputDecoration(
                      labelText: 'Model gambar (generator frame)',
                      hintText: 'dall-e-3 / flux — tergantung provider kamu',
                    ),
                    onChanged: (v) => s.imageModel = v.trim(),
                    onEditingComplete: () => widget.settings.save(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          _section('Template Perintah Cepat'),
          Card(
            child: Column(
              children: [
                for (final t in s.templates)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.bolt_rounded),
                    title: Text(t.title, style: const TextStyle(fontSize: 14)),
                    subtitle: Text(
                      t.prompt,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          onPressed: () => _addTemplate(t),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, size: 18),
                          onPressed: () async {
                            setState(() => s.templates.remove(t));
                            await widget.settings.save();
                          },
                        ),
                      ],
                    ),
                  ),
                ListTile(
                  leading: const Icon(Icons.add_circle_outline),
                  title: const Text(
                    'Tambah template',
                    style: TextStyle(fontSize: 14),
                  ),
                  onTap: () => _addTemplate(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          _section('Log Error'),
          Card(
            child: s.logs.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Belum ada error.',
                      style: TextStyle(fontSize: 13),
                    ),
                  )
                : Column(
                    children: [
                      for (final log in s.logs.take(20))
                        ListTile(
                          dense: true,
                          leading: const Icon(
                            Icons.error_outline,
                            size: 16,
                            color: Colors.orangeAccent,
                          ),
                          title: Text(
                            '${log.time}\n${log.message}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ),
                      ListTile(
                        dense: true,
                        leading: const Icon(
                          Icons.delete_sweep_outlined,
                          size: 18,
                        ),
                        title: const Text(
                          'Bersihkan log',
                          style: TextStyle(fontSize: 13),
                        ),
                        onTap: () async {
                          setState(() => s.logs.clear());
                          await widget.settings.save();
                        },
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 14),

          _section('Tentang'),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '402Company v1.0.0',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'AI coding agent pribadi. Semua percakapan, file, dan API key disimpan lokal di HP kamu dan tidak dikirim ke server mana pun selain base URL yang kamu tentukan.',
                    style: TextStyle(fontSize: 12, height: 1.5),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _statsCard() {
    return Card(
      child: FutureBuilder<List<Session>>(
        future: widget.sessions.list(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final list = snap.data ?? const <Session>[];
          var msgs = 0;
          var input = 0;
          var output = 0;
          var cost = 0.0;
          var hasPrice = false;
          for (final sess in list) {
            for (final m in sess.messages) {
              msgs++;
              final u = m.usage;
              if (u != null) {
                input += u.input;
                output += u.output;
                final c = s.costRupiah(u);
                if (c != null) {
                  cost += c;
                  hasPrice = true;
                }
              }
            }
          }
          Widget row(String label, String value) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Text(label, style: const TextStyle(fontSize: 13)),
                const Spacer(),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          );

          return Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                row('Total sesi', '${list.length}'),
                row('Total pesan', '$msgs'),
                row('Token masuk (input)', '$input'),
                row('Token keluar (output)', '$output'),
                row('Total token', '${input + output}'),
                if (hasPrice)
                  row(
                    'Estimasi biaya total',
                    'Rp${cost < 1 ? cost.toStringAsFixed(2) : cost.toStringAsFixed(0)}',
                  )
                else
                  Text(
                    'Isi harga Rp/1M token di Koneksi API untuk estimasi biaya.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _section(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8, top: 4),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.8,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}
