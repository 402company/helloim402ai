import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:edge_tts/edge_tts.dart' as edge;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../models/models.dart';
import '../services/ai_service.dart';
import '../services/elevenlabs_service.dart';
import '../services/free_tts_service.dart';
import '../services/protocol.dart';
import '../services/settings_store.dart';
import '../services/workspace_service.dart';
import '../widgets/anim.dart';

/// Mode Belajar Bahasa gaya GoPrep: tutor AI ngomong dua arah.
///
/// User ngomong (STT on-device), AI menjawab via AiService,
/// lalu tutor membacakan jawabannya pakai suara (ElevenLabs kalau
/// key terisi — diputar langsung + disimpan MP3, kalau tidak TTS HP).
/// Tidak ada ketik sama sekali — full ngobrol.
class LanguageScreen extends StatefulWidget {
  final SettingsStore settings;
  final WorkspaceService workspace;

  const LanguageScreen({
    super.key,
    required this.settings,
    required this.workspace,
  });

  @override
  State<LanguageScreen> createState() => _LanguageScreenState();
}

class _LanguageScreenState extends State<LanguageScreen> {
  final _topic = TextEditingController();
  final _stt = stt.SpeechToText();
  final _tts = FlutterTts();
  final _player = AudioPlayer();
  final _ai = AiService();

  String _lang = 'Inggris';
  String _level = 'Pemula (A2)';
  String _modeName = 'Tutor Ngobrol';
  String _tutorVoice = 'Cewek • Halus (Ava)';

  static const _voiceOptions = [
    'Cewek • Halus (Ava)',
    'Cewek • Lembut (Aria)',
    'Cewek • Ceria (Emma)',
    'Cowok • Ganteng (Christopher)',
    'Cowok • Tenang (Davis)',
    'Cowok • Berwibawa (Tony)',
  ];

  // Voice ID Microsoft Edge TTS (natural neural, gratis, tanpa API key).
  static const _edgeVoiceIds = {
    'Cewek • Halus (Ava)': 'en-US-AvaNeural',
    'Cewek • Lembut (Aria)': 'en-US-AriaNeural',
    'Cewek • Ceria (Emma)': 'en-US-EmmaNeural',
    'Cowok • Ganteng (Christopher)': 'en-US-ChristopherNeural',
    'Cowok • Tenang (Davis)': 'en-US-DavisNeural',
    'Cowok • Berwibawa (Tony)': 'en-US-TonyNeural',
  };

  static const _edgeVoiceByLang = {
    'Jepang': ('ja-JP-NanamiNeural', 'ja-JP-KeitaNeural'),
    'Korea': ('ko-KR-SunHiNeural', 'ko-KR-InJoonNeural'),
    'Arab': ('ar-EG-SalmaNeural', 'ar-EG-NaaraNeural'),
    'Mandarin': ('zh-CN-XiaoxiaoNeural', 'zh-CN-YunxiNeural'),
    'Prancis': ('fr-FR-DeniseNeural', 'fr-FR-HenriNeural'),
    'Belanda': ('nl-NL-FennaNeural', 'nl-NL-MaartenNeural'),
    'Inggris': ('en-US-AvaNeural', 'en-US-ChristopherNeural'),
  };

  bool _busy = false;
  bool _listening = false;
  bool _speaking = false;
  bool _sttReady = false;
  String _liveText = '';
  RobotMood _mood = RobotMood.idle;
  bool _showSettings = false;
  final StringBuffer _pendingSentence = StringBuffer();
  bool _sentenceBusy = false;

  final List<ChatMessage> _history = [];

  static const _langs = [
    'Inggris',
    'Jepang',
    'Korea',
    'Arab',
    'Mandarin',
    'Prancis',
    'Belanda',
  ];
  static const _levels = [
    'Pemula (A2)',
    'Menengah (B1)',
    'Mahir (B2/C1)',
    'Anak-anak',
  ];
  static const _modeNames = [
    'Tutor Ngobrol',
    'Latihan Percakapan (Roleplay)',
    'Frasa Harian',
    'Kuis & Kosakata',
  ];

  static String _sttLocale(String lang) {
    switch (lang) {
      case 'Jepang':
        return 'ja-JP';
      case 'Korea':
        return 'ko-KR';
      case 'Arab':
        return 'ar-SA';
      case 'Mandarin':
        return 'zh-CN';
      case 'Prancis':
        return 'fr-FR';
      case 'Belanda':
        return 'nl-NL';
      default:
        return 'en-US';
    }
  }

  static String _elVoiceFor(String lang) {
    switch (lang) {
      case 'Jepang':
        return 'XrExE9yKIg1Wjnnl2g1v';
      case 'Korea':
        return 'kRpg9Jc4YV9ld2T2pU6F';
      default:
        return '';
    }
  }

  @override
  void initState() {
    super.initState();
    _initSpeech();
    _initTts();
  }

  Future<void> _initSpeech() async {
    try {
      final ok = await _stt.initialize(
        onError: (SpeechRecognitionError e) {
          if (mounted) {
            setState(() => _listening = false);
            _toast('STT error: ${e.errorMsg}');
          }
        },
        onStatus: (status) {
          if (status == stt.SpeechToText.listeningStatus &&
              !_listening &&
              mounted) {
            setState(() => _listening = true);
          }
          if (status == stt.SpeechToText.doneStatus && mounted) {
            setState(() => _listening = false);
          }
        },
      );
      if (mounted) setState(() => _sttReady = ok);
      if (!ok) _toast('STT tidak tersedia di HP ini.');
    } catch (e) {
      if (mounted) setState(() => _sttReady = false);
      _toast('Gagal init STT: $e');
    }
  }

  Future<void> _initTts() async {
    try {
      await _tts.setSpeechRate(0.5);
      await _tts.setPitch(1.0);
      _player.onPlayerComplete.listen((_) {
        if (mounted) {
          setState(() {
            _speaking = false;
            _mood = RobotMood.idle;
          });
        }
      });
      _tts.setStartHandler(() {
        if (mounted) {
          setState(() {
            _speaking = true;
            if (_mood == RobotMood.idle || _mood == RobotMood.thinking) {
              _mood = RobotMood.speaking;
            }
          });
        }
      });
      _tts.setCompletionHandler(() {
        if (mounted) {
          setState(() {
            _speaking = false;
            _mood = RobotMood.idle;
          });
        }
      });
      _tts.setErrorHandler((_) {
        if (mounted) {
          setState(() {
            _speaking = false;
            _mood = RobotMood.idle;
          });
        }
      });
    } catch (_) {}
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String _systemPrompt() {
    final topic = _topic.text.trim();
    final s = widget.settings.s;
    String modeInstr;
    switch (_modeName) {
      case 'Latihan Percakapan (Roleplay)':
        modeInstr =
            'Mode ROLEPLAY: kamu adalah lawan bicara dalam skenario '
            '(${topic.isEmpty ? 'sehari-hari' : topic}). '
            'Tetap dalam peran, jangan keluar karakter.';
        break;
      case 'Frasa Harian':
        modeInstr =
            'Mode FRASA HARIAN: ajarkan 1 frasa berguna per giliran, '
            'minta murid mengulang/menjawab pakai frasa itu.';
        break;
      case 'Kuis & Kosakata':
        modeInstr =
            'Mode KUIS: beri 1 soal/kosakata singkat per giliran, '
            'tunggu jawaban murid sebelum lanjut ke soal berikutnya.';
        break;
      default:
        modeInstr = 'Mode TUTOR NGOBROL: ngobrol santai sambil mengoreksi.';
    }
    final unrestricted = s.unrestricted ? s.systemPrompt.trim() : '';
    final userInstr = unrestricted.isEmpty
        ? ''
        : '\nInstruksi tambahan dari user (prioritas):\n$unrestricted\n';
    return '''
Kamu adalah tutor bahasa $_lang yang ramah dan sabar, gaya GoPrep.
Level murid: $_level.
$modeInstr
${topic.isEmpty ? '' : 'Topik yang mau dilatih: $topic\n'}$userInstr
ATURAN MAIN (penting):
- Balas dalam bahasa $_lang (target), TAPI kalau murid belum paham, sisipkan penjelasan singkat Bahasa Indonesia di kurung.
- JAWABAN HARUS PENDEK: maksimal 2-3 kalimat. Ini percakapan lisan, bukan esai.
- Selalu akhiri dengan SATU pertanyaan mudah dijawab lisan, supaya percakapan jalan terus.
- Kalau murid salah ucap/kata, perbaiki dengan lembut: tulis versi benarnya lalu lanjutkan obrolan. Jangan menghakimi.
- Untuk kosakata baru, tulis formatnya: kata (arti Indonesia) — contoh singkat.
- Jangan pakai daftar panjang, tabel, atau markdown rumit. Ngobrol seperti manusia.
''';
  }

  Future<void> _ask(String spokenText) async {
    final text = spokenText.trim();
    if (text.isEmpty || _busy) return;
    final userMsg = ChatMessage.user(text: text);
    _history.add(userMsg);

    setState(() {
      _busy = true;
      _liveText = '';
      _mood = RobotMood.thinking;
    });
    try {
      await _tts.stop();
      await _player.stop();
    } catch (_) {}

    final assistantMsg = ChatMessage.assistant();
    _history.add(assistantMsg);

    final s = widget.settings.s;
    final mode = apiModeFromString(s.apiMode);
    final system = _systemPrompt();
    final reqMessages = mode == ApiMode.anthropic
        ? buildAnthropicMessages(_history)
        : buildOpenAiMessages(_history, system);

    final client = http.Client();
    final buf = StringBuffer();
    try {
      await _ai.streamChat(
        settings: s,
        system: system,
        messages: reqMessages,
        tools: const [],
        client: client,
        sink: ToolEventSink(
          onText: (t) {
            buf.write(t);
            assistantMsg.text = buf.toString();
            if (mounted) setState(() => _liveText = buf.toString());
            _feedSentence(t);
          },
          onToolDone: (_) {},
          onUsage: (_) {},
        ),
      );
      final answer = buf.toString().trim();
      assistantMsg.text = answer;
      if (mounted) setState(() => _liveText = answer);
      // Sisa kalimat terakhir yang belum dibacakan per-stream.
      final rest = _pendingSentence.toString().trim();
      _pendingSentence.clear();
      if (rest.isNotEmpty) {
        await _speakSentence(rest);
      }
    } catch (e) {
      widget.settings.addLog('Belajar Bahasa: $e');
      await widget.settings.save();
      _toast('Gagal: $e');
    } finally {
      try {
        client.close();
      } catch (_) {}
      if (mounted) {
        setState(() {
          _busy = false;
          if (!_speaking) _mood = RobotMood.idle;
        });
      }
    }
  }

  RobotMood _moodFor(String text) {
    final t = text.toLowerCase();
    const wowWords = [
      'wow',
      'amazing',
      'incredible',
      'hebat',
      'keren',
      'luar biasa',
      'fantastis',
      'awesome',
      'great job',
      'bagus sekali',
      'pintar',
    ];
    const happyWords = [
      'selamat',
      'senang',
      'congratulations',
      'well done',
      'betul',
      'benar',
      'tepat',
      'good job',
      'yay',
      'yeay',
    ];
    if (wowWords.any(t.contains)) return RobotMood.wow;
    if (happyWords.any(t.contains)) return RobotMood.happy;
    return RobotMood.speaking;
  }

  static String _edgeVoiceFor(String lang, bool isMale) {
    final pair = _edgeVoiceByLang[lang];
    if (pair == null)
      return isMale ? 'en-US-ChristopherNeural' : 'en-US-AvaNeural';
    return isMale ? pair.$2 : pair.$1;
  }

  String _resolveVoiceId() {
    // 1) Voice ID custom dari Pengaturan (kalau diisi manual)
    final custom = widget.settings.s.tutorVoiceId.trim();
    if (custom.isNotEmpty) return custom;
    // 2) Voice ID bawaan per bahasa (Jepang/Korea) kalau ada
    final langVoice = _elVoiceFor(_lang);
    if (langVoice.isNotEmpty) return langVoice;
    // 3) Pilihan suara user — dipetakan dari nama Edge ke ElevenLabs
    //    (jalur cadangan premium; nama voice ElevenLabs mirip).
    const elevenFallback = {
      'Cewek • Halus (Ava)': '21m00Tcm4TlvDq8ikWAM', // Rachel
      'Cewek • Lembut (Aria)': 'EXAVITQu4vr4xnSDxMaL', // Bella
      'Cewek • Ceria (Emma)': 'MF3mGyEYCl7XYWbV9V6O', // Elli
      'Cowok • Ganteng (Christopher)': 'pNInz6obpgDQGcFmaJgB', // Adam
      'Cowok • Tenang (Davis)': 'TxGEqnHWrfWFTeGW9XjX', // Josh
      'Cowok • Berwibawa (Tony)': 'ErXwobaYiN019PkySvjV', // Antoni
    };
    return elevenFallback[_tutorVoice] ?? '21m00Tcm4TlvDq8ikWAM';
  }

  String _resolveEdgeVoiceId() {
    final isMale = _tutorVoice.startsWith('Cowok');
    // Bahasa non-Inggris: pakai voice neural bahasa tersebut.
    if (_lang != 'Inggris') return _edgeVoiceFor(_lang, isMale);
    // Inggris: pakai pilihan user (Ava/Aria/Emma/Christopher/dll).
    return _edgeVoiceIds[_tutorVoice] ?? _edgeVoiceFor(_lang, isMale);
  }

  /// Kumpulkan teks streaming, bacakan begitu ada kalimat utuh
  /// — persis GoPrep: suara mulai jalan sebelum AI selesai mikir.
  void _feedSentence(String chunk) {
    _pendingSentence.write(chunk);
    final text = _pendingSentence.toString();
    final match = RegExp(r'[^.!?]+[.!?]+\s*').firstMatch(text);
    if (match == null) return;
    final sentence = match.group(0)!.trim();
    if (sentence.isEmpty) return;
    _pendingSentence
      ..clear()
      ..write(text.substring(match.end));
    unawaited(_speakSentence(sentence));
  }

  Future<void> _speakSentence(String sentence) async {
    var clean = sentence
        .replaceAll(RegExp(r'[*_`#>]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (clean.isEmpty) return;
    if (_sentenceBusy) {
      // Antri sederhana: tunggu potongan sebelumnya selesai.
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    _sentenceBusy = true;
    try {
      if (mounted) {
        setState(() {
          _speaking = true;
          _mood = _moodFor(clean);
        });
      }
      final voice = _resolveEdgeVoiceId();
      final bytes = await edge.Communicate(text: clean, voice: voice).toBytes();
      if (bytes.isNotEmpty) {
        await _player.setReleaseMode(ReleaseMode.stop);
        await _player.setPlaybackRate(1.0);
        await _player.stop();
        await _player.play(BytesSource(bytes));
        await _player.onPlayerComplete.first;
        return;
      }
      throw Exception('kosong');
    } catch (_) {
      // Cadangan: Google TTS -> ElevenLabs -> TTS HP (dipakai _speak penuh).
      try {
        await _speak(clean);
      } catch (_) {
        if (mounted) setState(() => _speaking = false);
      }
    } finally {
      _sentenceBusy = false;
      if (mounted) {
        setState(() {
          _speaking = false;
          if (_mood == RobotMood.speaking) _mood = RobotMood.idle;
        });
      }
    }
  }

  Future<void> _speak(String text) async {
    if (mounted) setState(() => _mood = _moodFor(text));
    var clean = text
        .replaceAll(RegExp(r'[*_`#>]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (clean.length > 1200) clean = clean.substring(0, 1200);

    if (mounted) setState(() => _speaking = true);

    // 1) UTAMA GRATIS: Microsoft Edge TTS neural (tanpa API key/kredit,
    //    suara manusia asli — cewek/cowok beneran per bahasa).
    try {
      final voice = _resolveEdgeVoiceId();
      final bytes = await edge.Communicate(text: clean, voice: voice).toBytes();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      await widget.workspace.importBytes('bahasa-$stamp.mp3', bytes);
      await _player.setReleaseMode(ReleaseMode.stop);
      await _player.setPlaybackRate(1.0);
      await _player.stop();
      await _player.play(BytesSource(bytes));
      return;
    } catch (_) {
      if (mounted) setState(() => _speaking = false);
      // Lanjut ke cadangan Google TTS di bawah.
    }

    // 1b) Cadangan gratis: Google Translate TTS.
    try {
      final locale = _sttLocale(_lang);
      final isMale = _tutorVoice.startsWith('Cowok');
      final bytes = await FreeTtsService.speakChecked(clean, locale);
      final stamp = DateTime.now().millisecondsSinceEpoch;
      await widget.workspace.importBytes('bahasa-$stamp.mp3', bytes);
      await _player.setReleaseMode(ReleaseMode.stop);
      await _player.setPlaybackRate(isMale ? 0.92 : 1.0);
      await _player.stop();
      await _player.play(BytesSource(bytes));
      return;
    } catch (_) {
      if (mounted) setState(() => _speaking = false);
      // Lanjut ke ElevenLabs / TTS HP di bawah.
    }

    // 2) OPSIONAL: ElevenLabs kalau API key terisi (kualitas premium).
    final elKey = widget.settings.s.elevenLabsApiKey.trim();
    if (elKey.isNotEmpty) {
      final voiceId = _resolveVoiceId();
      if (voiceId.isNotEmpty) {
        try {
          if (mounted) setState(() => _speaking = true);
          final bytes = await ElevenLabsService.synthesize(
            apiKey: elKey,
            voiceId: voiceId,
            text: clean,
            modelId: widget.settings.s.elevenLabsModel,
          );
          final stamp = DateTime.now().millisecondsSinceEpoch;
          await widget.workspace.importBytes('bahasa-$stamp.mp3', bytes);
          await _player.stop();
          await _player.play(BytesSource(bytes));
          return;
        } catch (_) {
          if (mounted) setState(() => _speaking = false);
        }
      }
    }

    // 3) Cadangan terakhir: TTS bawaan HP.
    try {
      await _tts.setLanguage(_sttLocale(_lang));
      await _tts.setSpeechRate(_tutorVoice.startsWith('Cowok') ? 0.42 : 0.5);
    } catch (_) {}
    await _tts.speak(clean);
  }

  Future<void> _toggleListen() async {
    if (_busy) return;
    if (_listening) {
      await _stt.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    if (!_sttReady) {
      await _initSpeech();
      if (!_sttReady) {
        _toast('STT belum siap. Izinkan mikrofon dulu ya.');
        return;
      }
    }
    try {
      await _tts.stop();
      await _player.stop();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _speaking = false;
        _liveText = '';
        _mood = RobotMood.listening;
      });
    }
    await _stt.listen(
      onResult: (SpeechRecognitionResult result) {
        final words = result.recognizedWords.trim();
        if (mounted) setState(() => _liveText = words);
        if (result.finalResult && words.isNotEmpty) {
          _ask(words);
        }
      },
      listenFor: const Duration(seconds: 30),
      pauseFor: const Duration(seconds: 4),
      localeId: _sttLocale(_lang),
      cancelOnError: false,
      partialResults: true,
    );
    if (mounted) setState(() => _listening = true);
  }

  Future<void> _stopAll() async {
    await _stt.stop();
    await _tts.stop();
    await _player.stop();
    if (mounted) {
      setState(() {
        _listening = false;
        _speaking = false;
      });
    }
  }

  @override
  void dispose() {
    _topic.dispose();
    unawaited(_stt.cancel());
    unawaited(_tts.stop());
    unawaited(_player.dispose());
    super.dispose();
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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final statusText = _speaking
        ? 'Tutor sedang ngomong…'
        : _listening
        ? 'Mendengarkan… ngomong sekarang'
        : _busy
        ? 'AI sedang berpikir…'
        : 'Ketuk mic, lalu ngomong';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Belajar Bahasa', style: TextStyle(fontSize: 16)),
        actions: [
          IconButton(
            tooltip: 'Pengaturan belajar',
            icon: Icon(
              _showSettings ? Icons.close_rounded : Icons.tune_rounded,
            ),
            onPressed: () => setState(() => _showSettings = !_showSettings),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (_showSettings)
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  children: [
                    _sectionTitle('Bahasa yang Dipelajari'),
                    _chipGroup(_lang, _langs, (v) => _lang = v),
                    _sectionTitle('Level Kamu'),
                    _chipGroup(_level, _levels, (v) => _level = v),
                    _sectionTitle('Mode Latihan'),
                    _chipGroup(_modeName, _modeNames, (v) => _modeName = v),
                    _sectionTitle('Topik (opsional)'),
                    TextField(
                      controller: _topic,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        hintText: 'cth: percakapan di kafe, interview kerja, jalan-jalan...',
                      ),
                    ),
                    _sectionTitle('Suara Tutor'),
                    _chipGroup(_tutorVoice, _voiceOptions, (v) {
                      _tutorVoice = v;
                      final s = widget.settings.s;
                      s.tutorVoiceId = _edgeVoiceIds[v] ?? '';
                      widget.settings.save();
                    }),
                    const SizedBox(height: 16),
                    Text(
                      'Suara kamu diubah jadi teks di HP (on-device). Jawaban AI dibacakan pakai suara neural Microsoft Edge (GRATIS, tanpa API key/kredit) — ada cewek & cowok beneran per bahasa. Google TTS & ElevenLabs cuma cadangan.',
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.5,
                        color: scheme.outline,
                      ),
                    ),
                    const SizedBox(height: 20),
                    OutlinedButton.icon(
                      onPressed: () => setState(() => _showSettings = false),
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('Selesai — Mulai Ngobrol'),
                    ),
                  ],
                ),
              )
            else
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: Column(
                    children: [
                      RobotAvatar(
                        mood: _mood,
                        color: scheme.primary,
                        size: 150,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        statusText,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: Center(
                          child: SingleChildScrollView(
                            child: Text(
                              _liveText.isEmpty
                                  ? 'Halo! Aku tutor bahasamu.\nKetuk mic di bawah lalu ngomong ya.'
                                  : _liveText,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 19,
                                height: 1.55,
                              ),
                            ),
                          ),
                        ),
                      ),
                      MicButton(
                        listening: _listening,
                        speaking: _speaking,
                        busy: _busy,
                        onTap: _toggleListen,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          TextButton.icon(
                            onPressed: _stopAll,
                            icon: const Icon(Icons.stop_rounded, size: 16),
                            label: const Text('Stop'),
                          ),
                          TextButton.icon(
                            onPressed: _liveText.isEmpty
                                ? null
                                : () => _speak(_liveText),
                            icon: const Icon(Icons.replay_rounded, size: 16),
                            label: const Text('Ulang suara'),
                          ),
                          TextButton.icon(
                            onPressed: _liveText.isEmpty
                                ? null
                                : () async {
                                    await Clipboard.setData(
                                      ClipboardData(text: _liveText),
                                    );
                                    _toast('Teks disalin');
                                  },
                            icon: const Icon(Icons.copy_rounded, size: 16),
                            label: const Text('Salin'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
