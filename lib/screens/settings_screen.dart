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
  bool _obscureKey = true;
  List<String> _fetchedModels = [];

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
