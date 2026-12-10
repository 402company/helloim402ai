import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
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
// lalu tutor membacakan jawabannya pakai suara (ElevenLabs kalau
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
            'Mode FRASA HARIANA: ajarkan 1 frasa berguna per giliran, '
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
          },
          onToolDone: (_) {},
          onUsage: (_) {},
        ),
      );
      if (mounted) setState(() => _liveText = buf.toString().trim());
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

  String _resolveVoiceId() {
    // 1) Voice ID custom dari Pengaturan (kalau diisi manual)
    final custom = widget.settings.s.tutorVoiceId.trim();
    if (custom.isNotEmpty) return custom;
    // 2) Voice ID bawaan per bahasa (Jepang/Korea) kalau ada
    final langVoice = _elVoiceFor(_lang);
    if (langVoice.isNotEmpty) return langVoice;
    // 3) Pilihan suara user — dipetaka dari nama Edge ke ElevenLabs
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

  /// Hanya mengupdate mood, tidak memainkan audio
  Future<void> _speak(String text) async {
    if (mounted) {
      setState(() => _mood = _moodFor(text));
    }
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
                      'Suara kamu diubah jadi teks di HP (on-device). '
                      'Jawaban AI dibacakan pakai suara neural Microsoft Edge (GRATIS, tanpa API key/kredit) — '
                      'ada cewek & cowok beneran per bahasa. Google TTS & ElevenLabs cuma cadangan. '
                      'Matikan suara diPengaturan jika hanya ingin baca teks.',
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

/// Mode Belajar Bahasa gaya GoPrep: tutor AI ngomong dua arah.
///
/// User ngomong (STT on-device), AI menjawab via AiService,
// lalu tutor membacakan jawabannya pakai suara (ElevenLabs kalau
// key terisi — diputar langsung + disimpan MP3, kalau tidak TTS HP).
// Tidak ada ketik sama sekali — full ngobrol.
class MicButton extends StatelessWidget {
  final bool listening;
  final bool speaking;
  final bool busy;
  final VoidCallback onTap;

  const MicButton({
    super.key,
    required this.listening,
    required this.speaking,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = listening || speaking;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 1, end: active ? 1.1 : 1),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutBack,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: Container(
        width: 96,
        height: 96,
        decoration: BoxDecoration(
          color: listening
              ? scheme.error
              : (speaking ? scheme.tertiary : scheme.primary),
          shape: const CircleBorder(),
          elevation: 4,
          shadowColor: scheme.primary.withValues(alpha: 0.4),
        ),
        child: Icon(
          speaking
              ? Icons.volume_up_rounded
              : listening
              ? Icons.mic_rounded
              : Icons.mic_none_rounded,
          color: Colors.white,
          size: 44,
        ),
      ),
    );
  }
}

class TypingDots extends StatefulWidget {
  final Color? color;
  final double size;

  const TypingDots({super.key, this.color, this.size = 7});

  @override
  State<TypingDots> createState() => _TypingDotsState;
}

class _TypingDotsState extends widget<TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _dot(int i, Color color) {
    const window = 0.6;
    final start = i * 0.2;
    final v0 = _c.value;
    final local = (v0 >= start && v0 <= start + window)
        ? (v0 - start) / window
        : 0.0;
    final v = math.sin(math.pi * local);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: widget.size * 0.3),
      child: Transform.translate(
        offset: Offset(0, -widget.size * 0.85 * v),
        child: Opacity(
          opacity: 0.32 + 0.68 * v,
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? Theme.of(context).colorScheme.primary;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [for (var i = 0; i < 3; i++) _dot(i, color)],
      ),
    );
  }
}

/// Ekspresi wajah robot tutor (dipakai tab Belajar Bahasa).
enum RobotMood {
  /// Diam / idle — senyum santai.
  idle,

  /// Sedang berpikir (AI streaming).
  thinking,

  /// Sedang mendengarkan user.
  listening,

  /// Sedang ngomong — mulut bergerak mengikuti ritme bicara.
  speaking,

  /// Kaget / wow (kata seru terdeteksi).
  wow,

  /// Senang / memuji.
  happy,
}

/// Avatar robot dengan ekspresi wajah yang berubah mengikuti status.
///
/// Digambar pakai CustomPaint: kepala membulat, antena, mata & mulut
/// berubah bentuk per mood. Saat [mood] == speaking, mulut beranimasi
/// buka-tutup memakai animasi berulang.
class RobotAvatar extends StatefulWidget {
  final RobotMood mood;
  final Color? color;
  final double size;

  const RobotAvatar({
    super.key,
    this.mood = RobotMood.idle,
    this.color,
    this.size = 120,
  });

  @override
  State<RobotAvatar> createState() => _RobotAvatarState;
}

class _RobotAvatarState extends State<RobotAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );

  @override
  void didUpdateWidget(RobotAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.mood == RobotMood.speaking && !_c.isAnimating) {
      _c.repeat(reverse: true);
    } else if (widget.mood != RobotMood.speaking && _c.isAnimating) {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? Theme.of(context).colorScheme.primary;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => CustomPaint(
        size: Size(widget.size, widget.size),
        painter: _RobotPainter(
          mood: widget.mood,
          color: color,
          mouthOpen: widget.mood == RobotMood.speaking ? _c.value : 0,
          blink: widget.mood == RobotMood.thinking ? _c.value : 0,
        ),
      ),
    );
  }
}

class _RobotPainter extends CustomPainter {
  final RobotMood mood;
  final Color color;
  final double mouthOpen; // 0..1 (animasi bicara)
  final double blink; // 0..1 (kedipan mata saat berpikir)

  _RobotPainter({
    required this.mood,
    required this.color,
    required this.mouthOpen,
    required this.blink,
  });

  @override
  bool shouldRepaint(covariant _RobotPainter old) => false;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;

    final dark = Color.lerp(color, const Color(0xFF101418), 0.35)!;
    final light = Color.lerp(color, Colors.white, 0.25)!;

    // Bayangan lantai.
    final shadowPaint = Paint()..color = Colors.black.withValues(alpha: 0.18);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, h * 0.94),
        width: w * 0.52,
        height: h * 0.07,
      ),
      shadowPaint,
    );

    // Antena.
    final stemPaint = Paint()
      ..color = dark
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.045
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(cx, h * 0.30), Offset(cx, h * 0.16), stemPaint);
    final bobbleColor = mood == RobotMood.speaking
        ? Colors.greenAccent
        : mood == RobotMood.listening
        ? Colors.orangeAccent
        : light;
    canvas.drawCircle(
      Offset(cx, h * 0.12),
      w * 0.055,
      Paint()..color = bobbleColor,
    );

    // Kepala (kotak membulat).
    final headRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.16, h * 0.28, w * 0.68, h * 0.56),
      Radius.circular(w * 0.16),
    );
    final headPaint = Paint()..color = color;
    canvas.drawRRect(headRect, headPaint);
    // Kilau atas.
    final gloss = Paint()..color = Colors.white.withValues(alpha: 0.22);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.22, h * 0.33, w * 0.56, h * 0.14),
        Radius.circular(w * 0.07),
      ),
      gloss,
    );

    // Telinga / ear-muffs.
    final earPaint = Paint()..color = dark;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.08, h * 0.48, w * 0.09, h * 0.18),
        Radius.circular(w * 0.04),
      ),
      earPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.83, h * 0.48, w * 0.09, h * 0.18),
        Radius.circular(w * 0.04),
      ),
      earPaint,
    );

    // Layar wajah.
    final faceRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.24, h * 0.37, w * 0.52, h * 0.38),
      Radius.circular(w * 0.10),
    );
    canvas.drawRRect(faceRect, Paint()..color = const Color(0xFF101418));

    final eyeY = h * 0.52;
    final eyeL = Offset(w * 0.40, eyeY);
    final eyeR = Offset(w * 0.60, eyeY);
    final eyePaint = Paint()
      ..color = mood == RobotMood.wow
          ? Colors.amberAccent
          : const Color(0xFF7CF2FF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.035
      ..strokeCap = StrokeCap.round;

    void drawEye(Offset c) {
      switch (mood) {
        case RobotMood.happy:
          // Mata bahagia: busur ke atas (∩)
          final p = Path()
            ..moveTo(c.dx - w * 0.045, c.dy + h * 0.01)
            ..quadraticBezierTo(
              c.dx,
              c.dy - h * 0.055,
              c.dx + w * 0.045,
              c.dy + h * 0.01,
            );
          canvas.drawPath(p, eyePaint);
          break;
        case RobotMood.thinking:
          // Mata menyipit bolak-balik (kedip perlahan)
          final open = 1 - (blink * 0.7);
          final ry = h * 0.028 * open + 0.002;
          canvas.drawOval(
            Rect.fromCenter(center: c, width: w * 0.07, height: ry * 2),
            Paint()..color = eyePaint.color,
          );
          break;
        case RobotMood.wow:
          canvas.drawCircle(c, w * 0.032, Paint()..color = eyePaint.color);
          break;
        case RobotMood.listening:
          // Mata fokus: titik agak besar dengan kilau
          canvas.drawCircle(c, w * 0.034, Paint()..color = eyePaint.color);
          canvas.drawCircle(
            Offset(c.dx - w * 0.01, c.dy - h * 0.012),
            w * 0.01,
            Paint()..color = Colors.white,
          );
          break;
        default:
          // Idle / speaking: mata bulat lembut
          canvas.drawCircle(c, w * 0.028, Paint()..color = eyePaint.color);
          canvas.drawCircle(
            Offset(c.dx - w * 0.008, c.dy - h * 0.01),
            w * 0.008,
            Paint()..color = Colors.white,
          );
          break;
      }
    }

    drawEye(eyeL);
    drawEye(eyeR);

    // Alis untuk mood wow / thinking.
    if (mood == RobotMood.wow || mood == RobotMood.thinking) {
      final browPaint = Paint()
        ..color = eyePaint.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.022
        ..strokeCap = StrokeCap.round;
      final dy = mood == RobotMood.wow ? eyeY - h * 0.075 : eyeY - h * 0.06;
      for (final ex in [eyeL.dx, eyeR.dx]) {
        final p = Path()
          ..moveTo(ex - w * 0.04, dy)
          ..lineTo(ex + w * 0.04, dy - h * 0.008);
        canvas.drawPath(p, browPaint);
      }
    }

    // Mulot.
    final mouthY = h * 0.66;
    final mouthPaint = Paint()
      ..color = const Color(0xFF7CF2FF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.032
      ..strokeCap = StrokeCap.round;
    switch (mood) {
      case RobotMood.speaking:
        // Buka-tutup mengikuti animasi bicara.
        final openH = (0.012 + mouthOpen * 0.035) * h;
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(cx, mouthY),
            width: w * 0.16,
            height: openH * 2,
          ),
          Paint()..color = mouthPaint.color,
        );
}