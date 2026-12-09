import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/ai_service.dart';
import '../services/settings_store.dart';
import '../widgets/anim.dart';

/// Layar awal: pilih provider, isi base URL + API key, pilih model.
class OnboardingScreen extends StatefulWidget {
  final SettingsStore settings;

  const OnboardingScreen({super.key, required this.settings});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _ai = AiService();
  late final TextEditingController _baseUrl;
  late final TextEditingController _apiKey;
  late final TextEditingController _model;

  String _mode = 'openai';
  String? _presetName;
  bool _obscureKey = true;
  bool _loading = false;
  bool _unrestricted = false;
  List<String> _models = [];

  @override
  void initState() {
    super.initState();
    final s = widget.settings.s;
    _baseUrl = TextEditingController(text: s.baseUrl);
    _apiKey = TextEditingController(text: s.apiKey);
    _model = TextEditingController(text: s.model);
    _mode = s.apiMode;
    _unrestricted = s.unrestricted;
  }

  @override
  void dispose() {
    _baseUrl.dispose();
    _apiKey.dispose();
    _model.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  void _applyPreset(ProviderPreset p) {
    setState(() {
      _presetName = p.name;
      _baseUrl.text = p.baseUrl;
      _mode = p.apiMode;
      _models = [];
    });
  }

  Future<void> _fetchModels() async {
    final s = widget.settings.s;
    s.baseUrl = _baseUrl.text.trim();
    s.apiKey = _apiKey.text.trim();
    s.apiMode = _mode;
    if (s.baseUrl.isEmpty) {
      _toast('Isi Base URL dulu');
      return;
    }
    setState(() => _loading = true);
    try {
      final models = await _ai.fetchModels(s);
      setState(() {
        _models = models;
        _loading = false;
      });
      _toast('${models.length} model ditemukan - pilih di bawah');
      if (models.isNotEmpty && _model.text.trim().isEmpty) {
        setState(() => _model.text = models.first);
      }
    } catch (e) {
      setState(() => _loading = false);
      widget.settings.addLog('Onboarding fetch: $e');
      _toast('Gagal: $e');
    }
  }

  Future<void> _pickModel() async {
    if (_models.isEmpty) {
      await _fetchModels();
      if (_models.isEmpty) return;
    }
    if (!mounted) return;
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pilih Model'),
        content: SizedBox(
          width: double.maxFinite,
          height: 380,
          child: ListView.builder(
            itemCount: _models.length,
            itemBuilder: (c, i) {
              final m = _models[i];
              return ListTile(
                dense: true,
                title: Text(
                  m,
                  style: const TextStyle(fontSize: 13, fontFamily: 'monospace'),
                ),
                onTap: () => Navigator.pop(ctx, m),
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
      setState(() => _model.text = selected);
    }
  }

  Future<void> _finish() async {
    final baseUrl = _baseUrl.text.trim();
    final apiKey = _apiKey.text.trim();
    final model = _model.text.trim();
    if (baseUrl.isEmpty) {
      _toast('Base URL wajib diisi');
      return;
    }
    if (model.isEmpty) {
      _toast('Model wajib diisi (bisa ketik manual atau Ambil Daftar Model)');
      return;
    }
    final s = widget.settings.s;
    s.baseUrl = baseUrl;
    s.apiKey = apiKey;
    s.model = model;
    s.apiMode = _mode;
    s.unrestricted = _unrestricted;
    s.onboarded = true;
    await widget.settings.save();
    _toast('Selamat datang di 402Company!');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
          children: [
            SlideFadeIn(
              offset: 18,
              duration: const Duration(milliseconds: 550),
              child: Center(
                child: Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        scheme.primary,
                        Color.lerp(scheme.primary, scheme.tertiary, 0.5) ??
                            scheme.primary,
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: scheme.primary.withValues(alpha: 0.35),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.smart_toy_rounded,
                    size: 46,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            const SlideFadeIn(
              delay: Duration(milliseconds: 120),
              child: Text(
                '402Company',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'SpaceGrotesk',
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'AI coding agent pribadi.\nPakai base URL & API key milikmu sendiri.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.5,
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
            const SizedBox(height: 26),

            // Provider
            Text(
              '1. Pilih Provider',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: scheme.primary,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in kProviderPresets)
                  ChoiceChip(
                    label: Text(p.name),
                    selected: _presetName == p.name,
                    onSelected: (_) => _applyPreset(p),
                  ),
                ChoiceChip(
                  label: const Text('Custom'),
                  selected: _presetName == 'Custom',
                  onSelected: (_) => setState(() {
                    _presetName = 'Custom';
                    _models = [];
                  }),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Koneksi
            Text(
              '2. Koneksi API',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: scheme.primary,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _baseUrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Base URL',
                hintText: 'https://api.openai.com',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _apiKey,
              obscureText: _obscureKey,
              decoration: InputDecoration(
                labelText: 'API Key',
                hintText: 'sk-...',
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureKey
                        ? Icons.visibility_rounded
                        : Icons.visibility_off_rounded,
                  ),
                  onPressed: () => setState(() => _obscureKey = !_obscureKey),
                ),
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: _mode,
              decoration: const InputDecoration(labelText: 'Tipe API'),
              items: const [
                DropdownMenuItem(
                  value: 'openai',
                  child: Text('OpenAI-compatible'),
                ),
                DropdownMenuItem(value: 'anthropic', child: Text('Anthropic')),
              ],
              onChanged: (v) => setState(() => _mode = v ?? 'openai'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _loading ? null : _fetchModels,
                    icon: _loading
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.cloud_download_rounded, size: 17),
                    label: const Text('Ambil Daftar Model'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickModel,
                    icon: const Icon(Icons.list_alt_rounded, size: 17),
                    label: const Text('Pilih Model'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _model,
              decoration: const InputDecoration(
                labelText: 'Model',
                hintText: 'ketik manual atau pilih dari daftar',
              ),
            ),
            if (_models.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '${_models.length} model tersedia di server ini',
                  style: TextStyle(fontSize: 11.5, color: scheme.outline),
                ),
              ),
            const SizedBox(height: 20),

            // Tanpa batasan
            Text(
              '3. Kontrol AI',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: scheme.primary,
              ),
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Tanpa Batasan',
                style: TextStyle(fontSize: 14.5),
              ),
              subtitle: const Text(
                'Matikan semua instruksi default aplikasi. AI hanya nurut system prompt milikmu. Bisa diatur kapan saja di Pengaturan.',
                style: TextStyle(fontSize: 12),
              ),
              value: _unrestricted,
              onChanged: (v) => setState(() => _unrestricted = v),
            ),
            const SizedBox(height: 24),

            FilledButton(
              onPressed: _finish,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: const Text(
                'Simpan & Mulai',
                style: TextStyle(fontSize: 15),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Data kamu (API key, chat, file) disimpan hanya di HP ini.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: scheme.outline),
            ),
          ],
        ),
      ),
    );
  }
}
