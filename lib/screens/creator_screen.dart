import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;

import '../services/elevenlabs_service.dart';
import '../services/settings_store.dart';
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
  final SettingsStore settings;

  const CreatorScreen({
    super.key,
    required this.workspace,
    required this.settings,
  });

  @override
  State<CreatorScreen> createState() => _CreatorScreenState();
}

enum _CaptionTrack { auto, indonesian, english }

class _CreatorScreenState extends State<CreatorScreen> {
  final _idea = TextEditingController();
  final _character = TextEditingController();
  final _narration = TextEditingController();
  late TextEditingController _elKey;
  late TextEditingController _elVoice;
  String _elModel = 'eleven_multilingual_v2';
  bool _generatingVoice = false;
  Uint8List? _lastAudio;
  String? _lastAudioRel;
  AudioPlayer? _player;
  FlutterTts? _tts;
  final _transcript = TextEditingController();
  final _ytLink = TextEditingController();
  String _tab = 'studio';
  bool _transcribing = false;
  bool _generatingImage = false;
  String _bibleText = '';
  Uint8List? _imageBytes;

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
    'Konsep Narasi + Naskah VO',
    'Prompt Video per Scene',
    'Prompt Gambar per Scene',
    'Voiceover + Subtitle SRT',
    'Judul, Hook, Caption & Hashtag',
    'Analisis Link → Alur Cerita Animasi',
    'Character Bible',
    'Prompt Thumbnail',
    'Kalender Konten 7/30 Hari',
    'Analisis Performa & Hook',
    'Clipper — Cari Momen Viral',
    'Clipper — Script Clip 30-60 Detik',
  ];
  static const _promptLangs = [
    'Prompt Inggris, Script Indonesia',
    'Semua Indonesia (Prompt + Script)',
  ];

  @override
  void initState() {
    super.initState();
    _elKey = TextEditingController(text: widget.settings.s.elevenLabsApiKey.isNotEmpty
        ? widget.settings.s.elevenLabsApiKey
        : '');
    _elVoice = TextEditingController(text: widget.settings.s.elevenLabsVoiceId.isNotEmpty
        ? widget.settings.s.elevenLabsVoiceId
        : '');
    _elModel = widget.settings.s.elevenLabsModel;
    unawaited(_loadBible());
  }

  Future<void> _loadBible({bool toast = false}) async {
    try {
      if (await widget.workspace.exists('kreator/character-bible.md')) {
        final c = await widget.workspace.read('kreator/character-bible.md');
        if (mounted) setState(() => _bibleText = c);
        if (toast) _toast('Character Bible dimuat ke semua prompt.');
      } else if (toast) {
        _toast('Belum ada bible. Isi Karakter Utama lalu Simpan Bible.');
      }
    } catch (_) {}
  }

  Future<void> _saveBible() async {
    final text = _character.text.trim();
    if (text.isEmpty) {
      _toast('Isi dulu deskripsi karakter utamanya.');
      return;
    }
    try {
      await widget.workspace.write(
        'kreator/character-bible.md',
        '# Character Bible\n\n$text',
      );
      setState(() => _bibleText = text);
      _toast('Bible disimpan — otomatis ikut di semua prompt.');
    } catch (e) {
      _toast('Gagal simpan bible: $e');
    }
  }

  Future<void> _saveTranscript() async {
    final text = _transcript.text.trim();
    if (text.isEmpty) {
      _toast('Transkrip masih kosong.');
      return;
    }
    final stamp = DateTime.now().millisecondsSinceEpoch;
    try {
      await widget.workspace.write('kreator/transkrip-$stamp.txt', text);
      _toast('Transkrip disimpan ke workspace.');
    } catch (e) {
      _toast('Gagal menyimpan: $e');
    }
  }

  String? _parseVideoId(String raw) {
    final url = raw.trim();
    if (url.isEmpty) return null;
    final patterns = [
      RegExp(r'youtu\.be/([\w-]{11})'),
      RegExp(r'[?&]v=([\w-]{11})'),
      RegExp(r'/shorts/([\w-]{11})'),
      RegExp(r'/live/([\w-]{11})'),
      RegExp(r'/embed/([\w-]{11})'),
      RegExp(r'^\s*([\w-]{11})\s*$'),
    ];
    for (final re in patterns) {
      final m = re.firstMatch(url);
      if (m != null) return m.group(1);
    }
    return null;
  }

  Future<List<(String, String)>> _fetchCaptionTracks(String videoId) async {
    final pageUrl = 'https://www.youtube.com/watch?v=$videoId';
    final pageResp = await http
        .get(
          Uri.parse(pageUrl),
          headers: {
            'User-Agent': 'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120 Mobile Safari/537.36',
            'Accept-Language': 'id-ID,id;q=0.9,en;q=0.8',
          },
        )
        .timeout(const Duration(seconds: 30));
    if (pageResp.statusCode != 200) {
      throw Exception(
        'Gagal membuka halaman YouTube (HTTP ${pageResp.statusCode})',
      );
    }
    final html = pageResp.body;
    final tracks = <(String, String)>[];
    final seen = <String>{};
    for (final m in RegExp(
      r'"baseUrl":\s*"(https://[^"]+)"[^}]*?"languageCode":\s*"([^"]+)"',
    ).allMatches(html)) {
      var base = m.group(1)!;
      final lang = m.group(2)!;
      base = base.replaceAll(r'\/', '/').replaceAll('&amp;', '&');
      final key = '$lang|$base';
      if (seen.add(key)) tracks.add((base, lang));
    }
    // Cadangan: pola languageCode dulu lalu baseUrl.
    if (tracks.isEmpty) {
      for (final m in RegExp(
        r'"languageCode":\s*"([^"]+)"[^}]*?"baseUrl":\s*"(https://[^"]+)"',
      ).allMatches(html)) {
        final lang = m.group(1)!;
        var base = m.group(2)!;
        base = base.replaceAll(r'\/', '/').replaceAll('&amp;', '&');
        final key = '$lang|$base';
        if (seen.add(key)) tracks.add((base, lang));
      }
    }
    return tracks;
  }

  Future<String> _fetchSubtitles(String videoId, _CaptionTrack prefer) async {
    final tracks = await _fetchCaptionTracks(videoId);
    if (tracks.isEmpty) {
      throw Exception(
        'Video ini tidak punya subtitle teks (caption). '
        'Coba video lain, atau pakai tombol Transkrip Video/Audio di bawah.',
      );
    }
    String pickLang() {
      bool isId(String l) => l.toLowerCase().startsWith('id');
      bool isEn(String l) => l.toLowerCase().startsWith('en');
      switch (prefer) {
        case _CaptionTrack.indonesian:
          for (final t in tracks) {
            if (isId(t.$2)) return t.$2;
          }
          break;
        case _CaptionTrack.english:
          for (final t in tracks) {
            if (isEn(t.$2)) return t.$2;
          }
          break;
        case _CaptionTrack.auto:
          for (final t in tracks) {
            if (isId(t.$2)) return t.$2;
          }
          for (final t in tracks) {
            if (isEn(t.$2)) return t.$2;
          }
          break;
      }
      return tracks.first.$2;
    }

    final lang = pickLang();
    final track = tracks.firstWhere((t) => t.$2 == lang);
    final sep = track.$1.contains('?') ? '&' : '?';
    final url = '${track.$1}${sep}fmt=json3';
    final resp = await http
        .get(Uri.parse(url))
        .timeout(const Duration(seconds: 30));
    if (resp.statusCode != 200) {
      throw Exception('Gagal ambil subtitle (HTTP ${resp.statusCode})');
    }
    final decoded = jsonDecode(resp.body);
    final events = decoded is Map ? decoded['events'] : null;
    final buf = StringBuffer();
    if (events is List) {
      for (final e in events) {
        if (e is! Map) continue;
        final segs = e['segs'];
        if (segs is! List) continue;
        final line = segs
            .whereType<Map>()
            .map((s) => '${s['utf8'] ?? ''}')
            .join()
            .replaceAll('\n', ' ')
            .trim();
        if (line.isEmpty) continue;
        if (buf.isNotEmpty) buf.write(' ');
        buf.write(line);
      }
    }
    var text = buf.toString().trim();
    if (text.isEmpty) {
      // Fallback XML3 (timedtext lama).
      final xmlResp = await http
          .get(Uri.parse('${track.$1}${sep}fmt=srv3'))
          .timeout(const Duration(seconds: 30));
      if (xmlResp.statusCode == 200) {
        final parts = RegExp(
          r'<p[^>]*>(.*?)</p>',
          dotAll: true,
        ).allMatches(xmlResp.body).map((m) => m.group(1)!.trim()).toList();
        text = parts.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
      }
    }
    if (text.isEmpty) {
      throw Exception(
        'Subtitle kosong. Coba track bahasa lain atau video lain.',
      );
    }
    return text;
  }

  /// Tempel link YouTube → ambil subtitle/transkrip videonya,
  /// lalu AI bedah polanya dan bikin alur cerita animasi yang sama persis
  /// strukturnya (cerita baru, pola sama).
  Future<void> _analyzeLink() async {
    final raw = _ytLink.text.trim();
    final videoId = _parseVideoId(raw);
    if (videoId == null) {
      _toast('Link YouTube tidak valid. Tempel link video/shorts yang benar.');
      return;
    }
    if (_transcribing) return;
    setState(() => _transcribing = true);
    try {
      final text = await _fetchSubtitles(videoId, _CaptionTrack.auto);
      _transcript.text = text;
      final stamp = DateTime.now().millisecondsSinceEpoch;
      await widget.workspace.write(
        'kreator/transkrip-yt-$videoId-$stamp.txt',
        'Sumber: https://www.youtube.com/watch?v=$videoId\n\n$text',
      );
      if (!mounted) return;
      setState(() => _mode = 'Analisis Link → Alur Cerita Animasi');
      _toast(
        'Transkrip YouTube jadi (${text.length} karakter). '
        'Prompt analisis disalin — tempel ke chat.',
      );
      await Clipboard.setData(ClipboardData(text: _buildPrompt()));
    } catch (e) {
      _toast('Ambil transkrip YouTube gagal: $e');
    } finally {
      if (mounted) setState(() => _transcribing = false);
    }
  }

  String _endpoint(String suffix) {
    final base = widget.settings.s.baseUrl.trim().replaceAll(
      RegExp(r'/+$'),
      '',
    );
    if (base.endsWith('/v1')) return '$base$suffix';
    return '$base/v1$suffix';
  }

  /// Transkrip video/audio pakai endpoint Whisper provider user
  /// (model diatur di Pengaturan > Model Tambahan, default whisper-1).
  Future<void> _transcribeVideo() async {
    if (_transcribing) return;
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const [
        'mp4',
        'mov',
        'mkv',
        'webm',
        'mp3',
        'wav',
        'm4a',
        'aac',
        'ogg',
      ],
    );
    if (result.isEmpty) return;
    final f = result.first;
    setState(() => _transcribing = true);
    try {
      final s = widget.settings.s;
      final bytes = await f.readAsBytes();
      final req = http.MultipartRequest(
        'POST',
        Uri.parse(_endpoint('/audio/transcriptions')),
      );
      if (s.apiKey.trim().isNotEmpty) {
        req.headers['Authorization'] = 'Bearer ${s.apiKey.trim()}';
      }
      req.fields['model'] = s.sttModel;
      req.fields['response_format'] = 'json';
      req.files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: f.name),
      );
      final streamed = await req.send().timeout(const Duration(seconds: 300));
      final body = await streamed.stream.bytesToString();
      if (streamed.statusCode != 200) {
        throw Exception('HTTP ${streamed.statusCode}: $body');
      }
      final decoded = jsonDecode(body);
      final text = decoded is Map ? '${decoded['text'] ?? ''}' : body;
      if (text.trim().isEmpty) throw Exception('Transkrip kosong dari server');
      _transcript.text = text;
      final stamp = DateTime.now().millisecondsSinceEpoch;
      await widget.workspace.write('kreator/transkrip-$stamp.txt', text);
      if (!mounted) return;
      setState(() {});
      _toast('Transkrip jadi (${text.length} karakter) — siap di-clip!');
    } catch (e) {
      _toast('Transkrip gagal: $e');
    } finally {
      if (mounted) setState(() => _transcribing = false);
    }
  }

  /// Buat 1 gambar frame pakai endpoint images provider user.
  Future<void> _generateImage() async {
    if (_generatingImage) return;
    final s = widget.settings.s;
    if (s.baseUrl.trim().isEmpty) {
      _toast('Isi Base URL dulu di Pengaturan.');
      return;
    }
    setState(() => _generatingImage = true);
    try {
      // Validasi size untuk OpenAI Images (hanya support: 1024x1024, 1024x1792, 1792x1024)
    final size = _ratio.startsWith('9:')
          ? '1024x1792'
          : _ratio.startsWith('16:')
          ? '1792x1024'
          : '1024x1024';
      final prompt =
          '${_character.text.trim()} ${_idea.text.trim()} '
          'style: $_style, genre: $_genre, cinematic lighting, '
          'consistent character design, high detail';
      final resp = await http
          .post(
            Uri.parse(_endpoint('/images/generations')),
            headers: {
              'Content-Type': 'application/json',
              if (s.apiKey.trim().isNotEmpty)
                'Authorization': 'Bearer ${s.apiKey.trim()}',
            },
            body: jsonEncode({
              'model': s.imageModel,
              'prompt': prompt,
              'n': 1,
              'size': size,
            }),
          )
          .timeout(const Duration(seconds: 180));
      if (resp.statusCode != 200) {
        throw Exception('HTTP ${resp.statusCode}: ${resp.body}');
      }
      final decoded = jsonDecode(resp.body);
      final data = decoded is Map ? decoded['data'] : null;
      if (data is! List || data.isEmpty) {
        throw Exception('Server tidak mengirim gambar');
      }
      final first = data.first as Map;
      Uint8List bytes;
      if (first['b64_json'] != null) {
        bytes = base64Decode('${first['b64_json']}');
      } else if (first['url'] != null) {
        final imgResp = await http.get(Uri.parse('${first['url']}'));
        bytes = imgResp.bodyBytes;
      } else {
        throw Exception('Format gambar tidak dikenal');
      }
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final rel = await widget.workspace.importBytes('frame-$stamp.png', bytes);
      if (!mounted) return;
      setState(() => _imageBytes = bytes);
      _toast('Gambar jadi: $rel');
    } catch (e) {
      _toast('Buat gambar gagal: $e');
    } finally {
      if (mounted) setState(() => _generatingImage = false);
    }
  }

  /// Export paket kreator (prompt + narasi + transkrip + bible) ke 1 ZIP.
  Future<void> _exportZip() async {
  /// Menampilkan prompt contoh berdasarkan ide & karakter
  String _getPromptSuggestion() {
    if (_idea.text.trim().isEmpty || _character.text.trim().isEmpty) return ;
    return '${_idea.text.trim()} tentang ${_character.text.trim()}, style: $_style, genre: $_genre, video ${_duration.round()} detik, ${_scenes.round()} scene, ratio $_ratio';
  }

  void _showPromptSuggestion() {
    final suggestion = _getPromptSuggestion();
    if (suggestion.isNotEmpty) {
      _toast(Prompt
    try {
      final archive = Archive();
      void add(String name, String content) {
        final bytes = utf8.encode(content);
        archive.addFile(ArchiveFile(name, bytes.length, bytes));
      }

      add('prompt.md', _buildPrompt());
      add('narasi.txt', _narration.text);
      add(
        'info-proyek.txt',
        'Ide: ${_idea.text}\nGaya: $_style\nGenre: $_genre\n'
            'Rasio: $_ratio\nDurasi: ${_duration.round()} detik\n'
            'Scene: ${_scenes.round()}\nMode: $_mode\n',
      );
      if (_transcript.text.trim().isNotEmpty) {
        add('transkrip.txt', _transcript.text);
      }
      if (_bibleText.trim().isNotEmpty) {
        add('character-bible.md', _bibleText);
      }
      final encoded = ZipEncoder().encode(archive);
      if (encoded == null) throw Exception('Gagal membuat ZIP');
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final rel = await widget.workspace.importBytes(
        'paket-kreator-$stamp.zip',
        encoded,
      );
      _toast('Paket ZIP disimpan: $rel');
    } catch (e) {
      _toast('Export ZIP gagal: $e');
    }
  }

  void _persistEl() {
    final s = widget.settings.s;
    s.elevenLabsApiKey = _elKey.text.trim();
    s.elevenLabsVoiceId = _elVoice.text.trim();
    s.elevenLabsModel = _elModel;
    widget.settings.save();
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  /// Render narasi pakai ElevenLabs API -> file MP3 di workspace.
  /// Gratisan tanpa key: tombol TTS HP bisa langsung bunyi (suara bawaan HP).
  /// Coba generate voice pakai Edge TTS (gratis, tanpa API key) dulu.
  Future<void> _tryEdgeTts(String text) async {
    try {
      // Resolve voice based on selected tutor voice
      final isMale = _elVoice.text.trim().startsWith('Cowok');
      final voice = 'en-US-AvaNeural'; // Default cewek, bisa diedit lagi
      final bytes = await edge.Communicate(text: text, voice: voice).toBytes();
      if (bytes.isNotEmpty) {
        final stamp = DateTime.now().millisecondsSinceEpoch;
        final rel = await widget.workspace.importBytes('voice-$stamp.mp3', bytes);
        if (!mounted) return;
        setState(() {
          _lastAudio = bytes;
          _lastAudioRel = rel;
        });
        _toast('MP3 narasi jadi via Edge TTS: $rel');
        return;
      }
    } catch (_) {
      // Fallback ke ElevenLabs atau TTS HP
    }
  }

  Future<void> _generateVoice() async {
    final text = _narration.text.trim();
    if (text.isEmpty) {
      _toast('Isi teks narasi dulu (atau bikin konsep narasi di atas).');
      return;
    }
    // Coba Edge TTS (gratis, tanpa API key) dulu sebelum minta key ElevenLabs
    try {
      await _tryEdgeTts(text);
      return;
    } catch (_) {
      // Lanjut ke ElevenLabs kalau Edge TTS gagal
    }
    final key = _elKey.text.trim();
    final voiceId = _elVoice.text.trim();
    if (key.isEmpty) {
      // Coba lagi Edge TTS dengan voice default
      try {
        await _tryEdgeTts(text);
        return;
      } catch (_) {
        _toast(
          'Isi ElevenLabs API Key dulu (elevenlabs.io), atau pakai tombol TTS HP di bawah.',
        );
        return;
      }
    }
    if (voiceId.isEmpty) {
      _toast('Isi Voice ID ElevenLabs dulu.');
      return;
    }
    _persistEl();
    setState(() => _generatingVoice = true);
    try {
      final bytes = await ElevenLabsService.synthesize(
        apiKey: key,
        voiceId: voiceId,
        text: text,
        modelId: _elModel,
      );
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final rel = await widget.workspace.importBytes('voice-$stamp.mp3', bytes);
      if (!mounted) return;
      setState(() {
        _lastAudio = bytes;
        _lastAudioRel = rel;
      });
      _toast('MP3 narasi jadi: $rel (tab Workspace)');
    } catch (e) {
      _toast('Gagal generate suara: $e');
    } finally {
      if (mounted) setState(() => _generatingVoice = false);
    }
  }

  Future<void> _playLast() async {
    final bytes = _lastAudio;
    if (bytes == null) {
      _toast('Belum ada MP3. Tekan "Buat MP3" dulu.');
      return;
    }
    _player ??= AudioPlayer();
    await _player!.stop();
    await _player!.play(BytesSource(bytes));
  }

  Future<void> _stopAll() async {
    await _player?.stop();
    await _tts?.stop();
  }

  /// TTS bawaan HP (Bahasa Indonesia) — tanpa API key, tanpa file MP3.
  Future<void> _speakDevice() async {
    final text = _narration.text.trim();
    if (text.isEmpty) {
      _toast('Isi teks narasi dulu.');
      return;
    }
    _tts ??= FlutterTts();
    await _tts!.stop();
    await _tts!.setLanguage('id-ID');
    await _tts!.setSpeechRate(0.5);
    await _tts!.setPitch(1.0);
    await _tts!.speak(text);
  }

  @override
  void dispose() {
    _idea.dispose();
    _character.dispose();
    _narration.dispose();
    _transcript.dispose();
    _ytLink.dispose();
    _elKey.dispose();
    _elVoice.dispose();
    final p = _player;
    if (p != null) unawaited(p.dispose());
    final t = _tts;
    if (t != null) t.stop();
    super.dispose();
  }

  String _buildPrompt() {
    final idea = _idea.text.trim();
    final character = _character.text.trim();
    final dur = _duration.round();
    final sceneCount = _scenes.round();
    final english = _promptLang.startsWith('Prompt Inggris');

    final common =
        '''
KONTEKS PRODUKSI
- Ide cerita: ${idea.isEmpty ? '(belum ditulis — tanyakan ide ceritanya ke saya dulu, jangan mengarang cerita lain)' : idea}
- Karakter utama: ${character.isEmpty ? '(buat 1 karakter utama yang memorable: nama, usia, penampilan, outfit khas, sifat)' : character}
- Gaya visual: $_style
- Genre: $_genre
- Rasio frame: $_ratio
- Target durasi: ~$dur detik, dibagi $sceneCount scene
- Bahasa: ${english ? 'script/dialog/voiceover Bahasa Indonesia; PROMPT video & gambar dalam Bahasa Inggris (siap paste ke generator AI)' : 'seluruh output Bahasa Indonesia'}
- ATURAN KONSISTENSI: deskripsi karakter utama (wajah, rambut, outfit, aksesoris) HARUS ditulis sama persis di setiap scene dan tidak berubah. Sebutkan juga style keywords yang sama di semua prompt.
''';

    const negative = '''
Negative prompt universal (tulis di setiap prompt): blurry, low quality, deformed hands, extra fingers, extra limbs, morphing face, inconsistent character, changing outfit, watermark, text, logo, distorted mouth''';
    final bibleBlock = _bibleText.trim().isEmpty
        ? ''
        : '\nCHARACTER BIBLE (pakai persis, jangan diubah):\n${_bibleText.trim()}\n';
    final clipExtra =
        ((_mode.startsWith('Clipper') || _mode.startsWith('Analisis Link')) &&
            _transcript.text.trim().isNotEmpty)
        ? '\n\nTRANSKRIP:\n${_transcript.text.trim()}'
        : '';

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
TUGAS: Buat prompt video SIAP PASTE untuk generator AI video (Kling / Runway / Pika / Hailuo / Luma), $sceneCount scene.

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
TUGAS: Buat prompt GAMBAR per scene (untuk Midjourney / DALL·E / Flux / Leonardo), $sceneCount gambar.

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
      case 'Konsep Narasi + Naskah VO':
        body =
            '''
TUGAS: Buat KONSEP NARASI + naskah voiceover siap rekaman/TTS.

1. KONSEP NARASI:
- Hook pembuka (1 kalimat, bikin lanjut nonton)
- Alur: pembuka → isi → klimaks → penutup + CTA
- Gaya narasi: storytelling / komedi / dokumenter serius (pilih 1, jelaskan alasannya)
- Emosi yang mau dibangun per bagian

2. NASKAH VOICEOVER final per scene (Bahasa Indonesia, natural dibaca keras, total ≈ $dur detik):
| Scene | Teks VO | Petunjuk intonasi & jeda |

3. Versi PENDEK 15 detik untuk teaser/trailer.
Setelah naskah jadi, saya akan render suaranya pakai ElevenLabs.
''';
        break;
      case 'Kalender Konten 7/30 Hari':
        body =
            '''
TUGAS: Buat kalender konten dari ide ini.

1. RENCANA 7 HARI (tabel): Hari | Judul | Hook 3 detik | Format (animasi/clip) | Jam posting saran.
2. VERSI 30 HARI: ulangi pola yang menang, variasikan tema. Tandai hari untuk: konten utama, clip dari konten lama, konten interaksi (tanya penonton).
Tema akun: ${idea.isEmpty ? '(tanya saya dulu niche/tema akunnya)' : idea}
''';
        break;
      case 'Analisis Performa & Hook':
        body = '''
TUGAS: Analisis performa konten saya (tanya data views/like/komentar per video kalau belum saya kasih).

1. Tabel ranking video teratas + pola hook yang menang.
2. Hook lemah yang harus dihindari (dari data).
3. 10 ide video lanjutan berdasarkan pola pemenang.
4. Skor hook untuk judul yang saya usulkan (kalau ada).
''';
        break;
      case 'Analisis Link → Alur Cerita Animasi':
        body =
            '''
TUGAS: Bedah video ini lalu buat ALUR CERITA ANIMASI BARU yang strukturnya SAMA PERSIS.
Saya kasih link/transkrip videonya di bawah. Jangan menyalin isi ceritanya — tiru POLANYA.

1. BEDAH POLA (singkat, per bagian):
- Hook pembuka: kalimat/formatnya, kenapa nempel dalam 3 detik pertama
- Struktur per scene: jumlah scene, fungsi tiap scene (setup/konflik/twist/penutup), durasi relatif tiap bagian
- Ritme: kapan lucu/penasaran/emosional, pola kalimat yang dipakai (kalimat pendek? punchline? pertanyaan retorika?)
- Penutup & CTA: closing + ajakan follow/komentar

2. CERITA ANIMASI BARU DENGAN POLA YANG SAMA PERSIS:
- Tema BARU: ${idea.isEmpty ? '(tanya saya dulu tema barunya, jangan pakai tema video aslinya)' : idea}
- Gaya visual: $_style, genre: $_genre, durasi ±$dur detik, $sceneCount scene
- Script tabel per scene (sama formatnya seperti video aslinya): Scene | Durasi | Visual | Dialog/VO | SFX
- Prompt video per scene (Bahasa Inggris, siap paste) + dialog Bahasa Indonesia
- Judul + caption + hashtag

ATURAN KEKAL: karakter, nama, tempat, dan peristiwa HARUS BARU. Yang ditiru hanya struktur, ritme, dan tekniknya.
''';
        break;
      case 'Clipper — Cari Momen Viral':
        body = '''
TUGAS: Kamu CLIPPER profesional. Saya kasih transkrip video panjang (tanya saya dulu transkripnya kalau belum ada).

1. TEMUKAN 10 calon clip paling berpeluang viral. Format tabel:
| # | Timestamp mulai–selesai | Kalimat hook (persis dari transkrip) | Kenapa momen ini kuat (emosi/konflik/plot-twist/relate) | Judul clip |
2. Untuk Top 3 clip: caption posting + 15 hashtag + saran teks overlay besar di layar.
3. Urutkan dari yang PALING viral dulu. Jangan ambil momen datar/transisi.
Target klip: mandiri (orang yang belum nonton video panjangnya tetap paham & ketagihan), durasi 20-60 detik.
''';
        break;
      case 'Clipper — Script Clip 30-60 Detik':
        body = '''
TUGAS: Ubah bagian transkrip yang saya kasih menjadi SCRIPT CLIP mandiri 30-60 detik (tanya transkripnya dulu kalau belum ada).

1. COLD OPEN: kalimat pertama = hook terkuat, tanpa intro/perkenalan.
2. SCRIPT per detik (tabel): Waktu | Audio (ucapan persis) | Teks di layar | B-roll/visual pendukung.
3. SUBTITLE per baris (maks 42 karakter/baris, siap CapCut).
4. Ending LOOP: kalimat penutup nyambung balik ke hook di awal.
5. Judul clip + caption + 15 hashtag.
''';
        break;
      default: // Paket Lengkap
        body =
            '''
TUGAS: Buat PAKET PRODUKSI LENGKAP animasi AI ini, pakai struktur berikut:

## A. SCRIPT (tabel)
| Scene | Durasi (dtk) | Visual | Dialog / Voiceover | Musik / SFX |
Total ≈ $dur detik, $sceneCount scene.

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
$body$clipExtra$bibleBlock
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('402XXX Studio', style: TextStyle(fontSize: 16)),
        actions: const [SizedBox(width: 4)],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'studio',
                  icon: Icon(Icons.movie_rounded, size: 17),
                  label: Text('Studio'),
                ),
                ButtonSegment(
                  value: 'narasi',
                  icon: Icon(Icons.record_voice_over_rounded, size: 17),
                  label: Text('Narasi'),
                ),
                ButtonSegment(
                  value: 'clipper',
                  icon: Icon(Icons.content_cut_rounded, size: 17),
                  label: Text('Clipper'),
                ),
              ],
              selected: {_tab},
              onSelectionChanged: (s) => setState(() => _tab = s.first),
            ),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              switchInCurve: Curves.easeOutCubic,
              transitionBuilder: (child, anim) {
                final offset = Tween<Offset>(
                  begin: const Offset(0, 0.04),
                  end: Offset.zero,
                ).animate(anim);
                return FadeTransition(
                  opacity: anim,
                  child: SlideTransition(position: offset, child: child),
                );
              },
              child: KeyedSubtree(
                key: ValueKey(_tab),
                child: _tab == 'narasi'
                    ? _narasiTab()
                    : _tab == 'clipper'
                    ? _clipperTab()
                    : _studioTab(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _studioTab() {
    final scheme = Theme.of(context).colorScheme;
    final prompt = _buildPrompt();
    return ListView(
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
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _saveBible,
                icon: const Icon(Icons.bookmark_added_rounded, size: 17),
                label: const Text('Simpan Character Bible'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _loadBible(toast: true),
                icon: const Icon(Icons.folder_open_rounded, size: 17),
                label: const Text('Muat Bible'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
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
            for (final m in _modes) DropdownMenuItem(value: m, child: Text(m)),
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
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 12),
            childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            title: const Text(
              'Preview Prompt',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Prompt tersusun otomatis — ketuk untuk lihat',
              style: TextStyle(fontSize: 11.5),
            ),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: SelectableText(
                  prompt,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                    height: 1.45,
                  ),
                ),
              ),
            ],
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
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _generatingImage ? null : _generateImage,
                icon: _generatingImage
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.image_rounded, size: 18),
                label: Text(
                  _generatingImage ? 'Merender...' : 'Buat Gambar Frame',
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _exportZip,
                icon: const Icon(Icons.archive_rounded, size: 18),
                label: const Text('Export ZIP'),
              ),
            ),
          ],
        ),
        if (_imageBytes != null) ...[
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.memory(
              _imageBytes!,
              height: 200,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
          ),
        ],
        const SizedBox(height: 10),
        Text(
          'Cara pakai: salin prompt → paste ke chat 402Company (model mana pun) → hasilkan script & prompt tiap scene → paste prompt-nya ke generator video favoritmu (Kling/Runway/Hailuo/dll).',
          style: TextStyle(fontSize: 12, height: 1.5, color: scheme.outline),
        ),
      ],
    );
  }

  Widget _narasiTab() {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        _sectionTitle('🎙️ Narasi AI — ElevenLabs (suara asli MP3)'),
        TextField(
          controller: _elKey,
          obscureText: true,
          onChanged: (_) => _persistEl(),
          decoration: const InputDecoration(
            labelText: 'ElevenLabs API Key',
            hintText: 'sk_... dari elevenlabs.io (gratis ada kuotanya)',
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _elVoice,
          onChanged: (_) => _persistEl(),
          decoration: const InputDecoration(
            labelText: 'Voice ID',
            hintText: 'cth: 21m00Tcm4TlvDq8ikWAM (Rachel)',
          ),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: _elModel,
          decoration: const InputDecoration(labelText: 'Model ElevenLabs'),
          items: const [
            DropdownMenuItem(
              value: 'eleven_multilingual_v2',
              child: Text('Multilingual v2 (paling stabil, Indo OK)'),
            ),
            DropdownMenuItem(
              value: 'eleven_flash_v2_5',
              child: Text('Flash v2.5 (cepat & hemat kuota)'),
            ),
            DropdownMenuItem(
              value: 'eleven_turbo_v2_5',
              child: Text('Turbo v2.5 (cepat, kualitas menengah)'),
            ),
          ],
          onChanged: (v) => setState(() {
            _elModel = v ?? _elModel;
            _persistEl();
          }),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _narration,
          minLines: 3,
          maxLines: 8,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Teks Narasi (edit bebas di sini)',
            hintText: 'Tempel naskah voiceover dari AI, atau ketik sendiri...',
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _generatingVoice ? null : _generateVoice,
                icon: _generatingVoice
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.record_voice_over_rounded, size: 18),
                label: Text(_generatingVoice ? 'Merender...' : 'Buat MP3'),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: _lastAudio == null ? null : _playLast,
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: const Text('Putar'),
            ),
            IconButton(
              tooltip: 'Stop',
              onPressed: _stopAll,
              icon: const Icon(Icons.stop_rounded),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _speakDevice,
            icon: const Icon(Icons.volume_up_rounded, size: 18),
            label: const Text('Coba langsung: TTS HP (tanpa API key)'),
          ),
        ),
        if (_lastAudioRel != null)
          Text(
            'MP3 terakhir: $_lastAudioRel',
            style: TextStyle(fontSize: 12, color: scheme.outline),
          ),
        Text(
          'API key & Voice ID dari elevenlabs.io → Settings. Kuota gratis ada; teks panjang = kuota cepat habis, jadi render per scene saja.',
          style: TextStyle(fontSize: 11.5, height: 1.45, color: scheme.outline),
        ),
      ],
    );
  }

  Widget _clipperTab() {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Container(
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
          child: const Text(
            'Alur clipper: transkrip video panjang (otomatis pakai Whisper, atau tempel manual) → AI cari momen viral per timestamp → ubah jadi script clip 30-60 detik.',
            style: TextStyle(color: Colors.white, fontSize: 13, height: 1.45),
          ),
        ),
        _sectionTitle('Tempel Link YouTube → Analisis → Alur Cerita Baru'),
        TextField(
          controller: _ytLink,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.link_rounded),
            hintText: 'https://youtube.com/watch?v=... atau /shorts/...',
          ),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: _transcribing ? null : _analyzeLink,
          icon: _transcribing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.auto_awesome_rounded, size: 18),
          label: Text(
            _transcribing
                ? 'Mengambil transkrip...'
                : 'Analisis Link & Salin Prompt',
          ),
        ),
        Text(
          'App ambil subtitle/transkrip videonya otomatis, lalu prompt analisis disalin — tempel ke chat dan AI bikin alur cerita baru dengan struktur yang sama persis.',
          style: TextStyle(fontSize: 11.5, height: 1.45, color: scheme.outline),
        ),
        _sectionTitle('Transkrip (video/podcast/stream)'),
        TextField(
          controller: _transcript,
          minLines: 6,
          maxLines: 14,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: 'Tempel transkrip di sini, atau transkrip otomatis dari file video/audio...',
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _transcribing ? null : _transcribeVideo,
                icon: _transcribing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.subtitles_rounded, size: 18),
                label: Text(
                  _transcribing ? 'Mentranskrip...' : 'Transkrip Video/Audio',
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _saveTranscript,
                icon: const Icon(Icons.save_alt_rounded, size: 18),
                label: const Text('Simpan Transkrip'),
              ),
            ),
          ],
        ),
        Text(
          'Transkrip otomatis pakai model di Pengaturan > Model Tambahan (default whisper-1) lewat Base URL provider kamu.',
          style: TextStyle(fontSize: 11.5, height: 1.45, color: scheme.outline),
        ),
        _sectionTitle('Eksekusi Clipper'),
        FilledButton.icon(
          onPressed: () {
            setState(() => _mode = 'Clipper — Cari Momen Viral');
            _copyPrompt();
          },
          icon: const Icon(Icons.content_cut_rounded, size: 18),
          label: const Text('Salin Prompt: Cari 10 Momen Viral'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () {
            setState(() => _mode = 'Clipper — Script Clip 30-60 Detik');
            _copyPrompt();
          },
          icon: const Icon(Icons.movie_rounded, size: 18),
          label: const Text('Salin Prompt: Script Clip 30-60 Detik'),
        ),
        const SizedBox(height: 10),
        Text(
          'Setelah salin: paste prompt ini ke chat (Mode Agent) bareng transkripnya, atau tempel transkrip dulu di tab Clipper ini — transkrip otomatis ikut nempel di prompt.',
          style: TextStyle(fontSize: 12, height: 1.5, color: scheme.outline),
        ),
      ],
    );
  }
}
