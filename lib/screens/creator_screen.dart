import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/workspace_service.dart';
import '../widgets/anim.dart';

/// Studio Kreator Animasi AI.
///
/// User isi ide cerita + gaya, app merakit prompt produksi lengkap
/// (script, storyboard, prompt video/gambar per scene, VO + SRT,
/// judul/caption) yang tinggal ditempel ke AI / generator video,
/// atau disimpan sebagai file .md di workspace.
class CreatorScreen extends StatefulWidget {
  final WorkspaceService workspace;

  const CreatorScreen({super.key, required this.workspace});

  @override
  State<CreatorScreen> createState() => _CreatorScreenState();
}

class _CreatorScreenState extends State<CreatorScreen> {
  final _idea = TextEditingController();
  final _character = TextEditingController();

  String _style = 'Anime';
  String _genre = 'Komedi';
  String _ratio = '9:16 (TikTok/Reels/Shorts)';
  String _mode = 'Paket Lengkap';
  String _promptLang = 'Prompt Inggris, Script Indonesia';
  double _duration = 60;
  double _scenes = 8;

  static const _styles = [
    'Anime',
    '3D Kartun (Pixar-like)',
    'Realistik Sinematik',
    'Claymation',
    'Pixel Art',
    'Kartun 2D',
    'Anime Gelap / Horor',
  ];
  static const _genres = [
    'Komedi',
    'Horor',
    'Drama',
    'Motivasi / Inspirasi',
    'Edukasi',
    'Cerita Anak',
    'Action',
    'Romance',
  ];
  static const _ratios = [
    '9:16 (TikTok/Reels/Shorts)',
    '16:9 (YouTube)',
    '1:1 (Feed)',
    '4:5 (Feed portrait)',
  ];
  static const _modes = [
    'Paket Lengkap',
    'Script + Storyboard',
    'Prompt Video per Scene',
    'Prompt Gambar per Scene',
    'Voiceover + Subtitle SRT',
    'Judul, Hook, Caption & Hashtag',
    'Character Bible',
    'Prompt Thumbnail',
  ];
  static const _promptLangs = [
    'Prompt Inggris, Script Indonesia',
    'Semua Indonesia (Prompt + Script)',
  ];

  @override
  void dispose() {
    _idea.dispose();
    _character.dispose();
    super.dispose();
  }

  String _buildPrompt() {
    final idea = _idea.text.trim();
    final character = _character.text.trim();
    final dur = _duration.round();
    final n = _scenes.round();
    final english = _promptLang.startsWith('Prompt Inggris');

    final common =
        '''
KONTEKS PRODUKSI
- Ide cerita: ${idea.isEmpty ? '(belum ditulis — tanyakan ide ceritanya ke saya dulu, jangan mengarang cerita lain)' : idea}
- Karakter utama: ${character.isEmpty ? '(buat 1 karakter utama yang memorable: nama, usia, penampilan, outfit khas, sifat)' : character}
- Gaya visual: $_style
- Genre: $_genre
- Rasio frame: $_ratio
- Target durasi: ~$dur detik, dibagi $_scenes scene
- Bahasa: ${english ? 'script/dialog/voiceover Bahasa Indonesia; PROMPT video & gambar dalam Bahasa Inggris (siap paste ke generator AI)' : 'seluruh output Bahasa Indonesia'}
- ATURAN KONSISTENSI: deskripsi karakter utama (wajah, rambut, outfit, aksesoris) HARUS ditulis sama persis di setiap scene dan tidak berubah. Sebutkan juga style keywords yang sama di semua prompt.
''';

    const negative = '''
Negative prompt universal (tulis di setiap prompt): blurry, low quality, deformed hands, extra fingers, extra limbs, morphing face, inconsistent character, changing outfit, watermark, text, logo, distorted mouth''';

    String body;
    switch (_mode) {
      case 'Script + Storyboard':
        body =
            '''
TUGAS: Tulis script animasi pendek lalu storyboard-nya.

1. SCRIPT (format tabel per scene):
| Scene | Durasi (dtk) | Visual yang terlihat | Dialog / Voiceover | Musik / SFX |
Total durasi harus ≈ $dur detik. Dialog AJAK PENONTON penasaran (hook kuat di 3 detik pertama).

2. STORYBOARD per scene:
- Deskripsi gambar kunci (komposisi, ekspresi, background detail)
- Gerakan kamera: static / pan / zoom-in / dolly / tracking
''';
        break;
      case 'Prompt Video per Scene':
        body =
            '''
TUGAS: Buat prompt video SIAP PASTE untuk generator AI video (Kling / Runway / Pika / Hailuo / Luma), $_scenes scene.

Untuk SETIAP scene tulis:
1. **Prompt (Bahasa Inggris, 1 paragraf):** subjek + aksi + ekspresi emosi + lokasi & waktu + pencahayaan + gaya visual $_style + motion kamera (mis. slow zoom-in, camera pan left, tracking shot) + rasio $_ratio.
2. **Image prompt awal** (frame pertama scene, Bahasa Inggris) — penting supaya karakter konsisten.
3. Dialog/VO Bahasa Indonesia untuk scene itu (1 baris).
4. $negative
Buat prompt saling nyambung (ending scene N = awal scene N+1).
''';
        break;
      case 'Prompt Gambar per Scene':
        body =
            '''
TUGAS: Buat prompt GAMBAR per scene (untuk Midjourney / DALL·E / Flux / Leonardo), $_scenes gambar.

Untuk SETIAP scene tulis:
1. **Prompt Bahasa Inggris lengkap:** karakter utama (deskripsi sama persis tiap scene) + aksi & ekspresi + lokasi + lighting + gaya $_style + detail sinematik (lens/angle) + --ar ${'9:16'.contains(_ratio) ? '9:16' : (_ratio.startsWith('16') ? '16:9' : (_ratio.startsWith('4') ? '4:5' : '1:1'))}.
2. **Variasi negatif:** $negative
3. Catatan konsistensi: seed/style reference yang harus dikunci kalau tools mendukungnya.
''';
        break;
      case 'Voiceover + Subtitle SRT':
        body =
            '''
TUGAS: Tulis naskah voice-over narasi untuk animasi ini.

1. NASKAH VOICEOVER: per scene, 1-2 kalimat Bahasa Indonesia yang natural dibaca keras, total ≈ $dur detik (±150 kata/menit).
2. SUBTITLE FORMAT SRT (siap import ke CapCut/Premiere), contoh format:
1
00:00:00,000 --> 00:00:03,200
(teks subtitle baris ini)

lanjutkan sampai akhir. Maksimal 2 baris per subtitle, ±42 karakter per baris.
3. Tabel scene → rentang waktu SRT supaya pas gambarnya.
''';
        break;
      case 'Judul, Hook, Caption & Hashtag':
        body = '''
TUGAS: Siapkan paket posting kontennya.

1. **HOOK 3 detik pertama**: 5 pilihan kalimat pembuka yang bikin orang berhenti scroll.
2. **Judul video**: 5 pilihan (pendek, penasaran, tanpa clickbait berlebihan).
3. **Caption posting**: 2 versi (TikTok & YouTube Shorts) dengan call-to-action di akhir.
4. **Hashtag**: 15-20 hashtag relevan (campur yang besar & niche).
5. **Teks overlay thumbnail**: 3-5 kata besar yang terbaca dari jauh.
''';
        break;
      case 'Character Bible':
        body =
            '''
TUGAS: Buat "Character Bible" supaya karakter konsisten di semua episode/scene.

1. PROFIL KARAKTER UTAMA: nama, umur, bentuk wajah, warna kulit, gaya & warna rambut, mata, outfit khas (atas/bawah/sepatu), aksesoris, ciri pembeda (tahi lalat, bekas luka, dll).
2. **DESKRIPSI MASTER (Bahasa Inggris)**: satu paragraf yang akan ditempel VERBATIM ke setiap prompt gambar/video.
3. KARAKTER PENDUKUNG (kalau ada): profil singkat + deskripsi master masing-masing.
4. ATURAN VISUAL: palet warna, gaya $_style yang dikunci, hal yang TIDAK BOLEH berubah.
5. SUARA: karakter suara narator/karakter (umur suara, logat, tempo) untuk TTS.
''';
        break;
      case 'Prompt Thumbnail':
        body =
            '''
TUGAS: Buat prompt thumbnail yang nendang.

1. **Prompt gambar (Bahasa Inggris)** untuk thumbnail: wajah karakter utama ekspresi kaget/senang besar memenuhi frame, background kontras, komposisi $_ratio, gaya $_style.
2. **Teks besar di thumbnail**: 3 pilihan, masing-masing 3-5 kata kapital.
3. Warna teks + outline yang terbaca di HP kecil.
4. $negative
Buat 3 variasi konsep thumbnail yang berbeda.
''';
        break;
      default: // Paket Lengkap
        body =
            '''
TUGAS: Buat PAKET PRODUKSI LENGKAP animasi AI ini, pakai struktur berikut:

## A. SCRIPT (tabel)
| Scene | Durasi (dtk) | Visual | Dialog / Voiceover | Musik / SFX |
Total ≈ $dur detik, $_scenes scene.

## B. STORYBOARD
Per scene: deskripsi gambar kunci + gerakan kamera.

## C. PROMPT VIDEO PER SCENE (Bahasa Inggris, siap paste)
Per scene: prompt paragraf + prompt gambar frame awal + dialog VO.
$negative

## D. VOICEOVER + SUBTITLE SRT
Naskah VO per scene + subtitle format SRT lengkap.

## E. PAKET POSTING
5 judul, hook 3 detik pertama, caption TikTok, 15 hashtag, teks thumbnail.
''';
    }

    return '''
Kamu adalah sutradara + penulis skenario animasi AI pendek bergaya kreator konten viral (ritme cepat ala video animasi TikTok/Shorts).

$common
$body
MULAI DARI SEKARANG. Kalau ada bagian yang kurang jelas, tanya saya dulu sebelum lanjut.
''';
  }

  Future<void> _copyPrompt() async {
    await Clipboard.setData(ClipboardData(text: _buildPrompt()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Prompt produksi disalin — paste ke AI')),
    );
  }

  Future<void> _savePrompt() async {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final rel = 'kreator/prompt-$stamp.md';
    try {
      await widget.workspace.write(rel, _buildPrompt());
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Disimpan ke workspace: $rel')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Gagal menyimpan: $e')));
    }
  }

  Widget _sectionTitle(String text) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: scheme.primary,
        ),
      ),
    );
  }

  Widget _chipGroup(
    String selected,
    List<String> options,
    ValueChanged<String> onSelect,
  ) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final o in options)
          ChoiceChip(
            label: Text(o, style: const TextStyle(fontSize: 12.5)),
            selected: selected == o,
            onSelected: (_) => setState(() => onSelect(o)),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final prompt = _buildPrompt();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kreator Animasi AI', style: TextStyle(fontSize: 16)),
        actions: const [SizedBox(width: 4)],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          SlideFadeIn(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    scheme.primary,
                    Color.lerp(scheme.primary, scheme.tertiary, 0.5) ??
                        scheme.primary,
                  ],
                ),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.movie_creation_rounded,
                    color: Colors.white,
                    size: 34,
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Dari ide → script → storyboard → prompt video AI → voiceover → posting. Gaya kreator animasi viral, tinggal paste.',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          _sectionTitle('1. Ide Cerita'),
          TextField(
            controller: _idea,
            minLines: 2,
            maxLines: 5,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'cth: Kucing oren yang takut air dipaksa nyebrang sungai buat pulang kampung...',
            ),
          ),
          _sectionTitle('2. Karakter Utama'),
          TextField(
            controller: _character,
            minLines: 1,
            maxLines: 3,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'cth: Milo, kucing oren gemuk 3 tahun, mata hijau, kalung merah ada lonceng...',
            ),
          ),
          _sectionTitle('3. Gaya Visual'),
          _chipGroup(_style, _styles, (v) => _style = v),
          _sectionTitle('4. Genre'),
          _chipGroup(_genre, _genres, (v) => _genre = v),
          _sectionTitle('5. Rasio Frame'),
          _chipGroup(_ratio, _ratios, (v) => _ratio = v),
          _sectionTitle('6. Durasi & Jumlah Scene'),
          Text(
            'Durasi ≈ ${_duration.round()} detik · ${_scenes.round()} scene',
            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
          ),
          Slider(
            value: _duration,
            min: 15,
            max: 300,
            divisions: 19,
            label: '${_duration.round()} dtk',
            onChanged: (v) => setState(() => _duration = v),
          ),
          Slider(
            value: _scenes,
            min: 3,
            max: 25,
            divisions: 22,
            label: '${_scenes.round()} scene',
            onChanged: (v) => setState(() => _scenes = v),
          ),
          _sectionTitle('7. Mau Dibuatin Apa?'),
          DropdownButtonFormField<String>(
            value: _mode,
            decoration: const InputDecoration(labelText: 'Mode output'),
            items: [
              for (final m in _modes)
                DropdownMenuItem(value: m, child: Text(m)),
            ],
            onChanged: (v) => setState(() => _mode = v ?? _mode),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: _promptLang,
            decoration: const InputDecoration(labelText: 'Bahasa prompt'),
            items: [
              for (final l in _promptLangs)
                DropdownMenuItem(value: l, child: Text(l)),
            ],
            onChanged: (v) => setState(() => _promptLang = v ?? _promptLang),
          ),
          _sectionTitle('Preview Prompt (tersusun otomatis)'),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: SelectableText(
              prompt,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 11.5,
                height: 1.45,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _copyPrompt,
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('Salin Prompt'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _savePrompt,
                  icon: const Icon(Icons.save_alt_rounded, size: 18),
                  label: const Text('Simpan .md'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Cara pakai: salin prompt → paste ke chat 402Company (model mana pun) → hasilkan script & prompt tiap scene → paste prompt-nya ke generator video favoritmu (Kling/Runway/Hailuo/dll).',
            style: TextStyle(fontSize: 12, height: 1.5, color: scheme.outline),
          ),
        ],
      ),
    );
  }
}
