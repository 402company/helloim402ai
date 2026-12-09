/// Tipe API yang dipakai aplikasi.
enum ApiMode { openai, anthropic }

ApiMode apiModeFromString(String s) =>
    s == 'anthropic' ? ApiMode.anthropic : ApiMode.openai;

String apiModeToString(ApiMode m) =>
    m == ApiMode.anthropic ? 'anthropic' : 'openai';

/// Gambar yang dilampirkan ke pesan (base64).
class ImgAttach {
  final String data;
  final String mime;

  ImgAttach({required this.data, required this.mime});

  Map<String, dynamic> toJson() => {'data': data, 'mime': mime};

  factory ImgAttach.fromJson(Map<String, dynamic> j) => ImgAttach(
    data: j['data'] as String? ?? '',
    mime: j['mime'] as String? ?? 'image/jpeg',
  );
}

/// File dari workspace yang dilampirkan ke prompt.
class FileAttach {
  final String path;
  final String content;

  FileAttach({required this.path, required this.content});

  Map<String, dynamic> toJson() => {'path': path, 'content': content};

  factory FileAttach.fromJson(Map<String, dynamic> j) => FileAttach(
    path: j['path'] as String? ?? '',
    content: j['content'] as String? ?? '',
  );
}

/// Usulan tool dari asisten (function calling).
class ToolProposal {
  String id;
  String name;
  String args;

  ToolProposal({required this.id, required this.name, this.args = ''});

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'args': args};

  factory ToolProposal.fromJson(Map<String, dynamic> j) => ToolProposal(
    id: j['id'] as String? ?? '',
    name: j['name'] as String? ?? '',
    args: j['args'] as String? ?? '',
  );
}

/// Rencana kerja yang diajukan AI (fitur Plan Mode).
class PlanData {
  List<String> steps;
  String status; // pending | approved | rejected | revised
  String? revised;

  PlanData({required this.steps, this.status = 'pending', this.revised});

  Map<String, dynamic> toJson() => {
    'steps': steps,
    'status': status,
    'revised': revised,
  };

  factory PlanData.fromJson(Map<String, dynamic> j) => PlanData(
    steps: (j['steps'] as List?)?.map((e) => '$e').toList() ?? <String>[],
    status: j['status'] as String? ?? 'pending',
    revised: j['revised'] as String?,
  );
}

/// Jumlah token pemakaian API.
class UsageData {
  int input;
  int output;

  UsageData({this.input = 0, this.output = 0});

  int get total => input + output;

  Map<String, dynamic> toJson() => {'in': input, 'out': output};

  factory UsageData.fromJson(Map<String, dynamic> j) => UsageData(
    input: (j['in'] as num?)?.toInt() ?? 0,
    output: (j['out'] as num?)?.toInt() ?? 0,
  );
}

/// Satu baris diff (' ' konten, '-' hilang, '+' tambahan).
class DiffLine {
  final String type;
  final String text;

  DiffLine(this.type, this.text);

  Map<String, dynamic> toJson() => {'t': type, 'x': text};

  factory DiffLine.fromJson(Map<String, dynamic> j) =>
      DiffLine(j['t'] as String? ?? ' ', j['x'] as String? ?? '');
}

/// Satu pesan dalam percakapan.
class ChatMessage {
  String id;
  String role; // user | assistant | tool | error
  String text;
  List<ImgAttach> images;
  List<FileAttach> files;
  List<ToolProposal> proposals; // untuk assistant

  // Khusus role 'tool':
  String? toolCallId;
  String? toolName;
  String toolStatus; // running | pending | done | rejected | error
  String? argsJson;
  PlanData? plan;
  List<DiffLine>? diff;

  UsageData? usage;
  bool isError;
  DateTime time;

  ChatMessage({
    required this.id,
    required this.role,
    this.text = '',
    List<ImgAttach>? images,
    List<FileAttach>? files,
    List<ToolProposal>? proposals,
    this.toolCallId,
    this.toolName,
    this.toolStatus = 'running',
    this.argsJson,
    this.plan,
    this.diff,
    this.usage,
    this.isError = false,
    DateTime? time,
  }) : images = images ?? <ImgAttach>[],
       files = files ?? <FileAttach>[],
       proposals = proposals ?? <ToolProposal>[],
       time = time ?? DateTime.now();

  factory ChatMessage.user({
    required String text,
    List<ImgAttach> images = const [],
    List<FileAttach> files = const [],
  }) => ChatMessage(
    id: _newId(),
    role: 'user',
    text: text,
    images: images,
    files: files,
  );

  factory ChatMessage.assistant() =>
      ChatMessage(id: _newId(), role: 'assistant');

  factory ChatMessage.error(String message) =>
      ChatMessage(id: _newId(), role: 'error', text: message, isError: true);

  factory ChatMessage.toolResult({
    required String toolCallId,
    required String toolName,
    String argsJson = '',
  }) => ChatMessage(
    id: _newId(),
    role: 'tool',
    toolCallId: toolCallId,
    toolName: toolName,
    argsJson: argsJson,
    toolStatus: 'running',
  );

  static String _newId() =>
      DateTime.now().microsecondsSinceEpoch.toString() +
      DateTime.now().microsecondsSinceEpoch.toRadixString(36);

  Map<String, dynamic> toJson() => {
    'id': id,
    'role': role,
    'text': text,
    'time': time.toIso8601String(),
    if (images.isNotEmpty) 'images': images.map((e) => e.toJson()).toList(),
    if (files.isNotEmpty) 'files': files.map((e) => e.toJson()).toList(),
    if (proposals.isNotEmpty)
      'proposals': proposals.map((e) => e.toJson()).toList(),
    if (toolCallId != null) 'toolCallId': toolCallId,
    if (toolName != null) 'toolName': toolName,
    'toolStatus': toolStatus,
    if (argsJson != null) 'argsJson': argsJson,
    if (plan != null) 'plan': plan!.toJson(),
    if (diff != null) 'diff': diff!.map((e) => e.toJson()).toList(),
    if (usage != null) 'usage': usage!.toJson(),
    'isError': isError,
  };

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
    id: j['id'] as String? ?? _newId(),
    role: j['role'] as String? ?? 'user',
    text: j['text'] as String? ?? '',
    time: DateTime.tryParse(j['time'] as String? ?? '') ?? DateTime.now(),
    images:
        (j['images'] as List?)
            ?.map(
              (e) => ImgAttach.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList() ??
        <ImgAttach>[],
    files:
        (j['files'] as List?)
            ?.map(
              (e) => FileAttach.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList() ??
        <FileAttach>[],
    proposals:
        (j['proposals'] as List?)
            ?.map(
              (e) => ToolProposal.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList() ??
        <ToolProposal>[],
    toolCallId: j['toolCallId'] as String?,
    toolName: j['toolName'] as String?,
    toolStatus: j['toolStatus'] as String? ?? 'done',
    argsJson: j['argsJson'] as String?,
    plan: j['plan'] == null
        ? null
        : PlanData.fromJson(Map<String, dynamic>.from(j['plan'] as Map)),
    diff: (j['diff'] as List?)
        ?.map((e) => DiffLine.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    usage: j['usage'] == null
        ? null
        : UsageData.fromJson(Map<String, dynamic>.from(j['usage'] as Map)),
    isError: j['isError'] as bool? ?? false,
  );
}

/// Sesi percakapan.
class Session {
  String id;
  String title;
  DateTime createdAt;
  DateTime updatedAt;
  bool planApproved;
  List<ChatMessage> messages;

  Session({
    required this.id,
    required this.title,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.planApproved = false,
    List<ChatMessage>? messages,
  }) : createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now(),
       messages = messages ?? <ChatMessage>[];

  factory Session.empty() => Session(
    id: DateTime.now().microsecondsSinceEpoch.toString(),
    title: 'Chat baru',
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'planApproved': planApproved,
    'messages': messages.map((e) => e.toJson()).toList(),
  };

  factory Session.fromJson(Map<String, dynamic> j) => Session(
    id: j['id'] as String? ?? DateTime.now().microsecondsSinceEpoch.toString(),
    title: j['title'] as String? ?? 'Chat',
    createdAt:
        DateTime.tryParse(j['createdAt'] as String? ?? '') ?? DateTime.now(),
    updatedAt:
        DateTime.tryParse(j['updatedAt'] as String? ?? '') ?? DateTime.now(),
    planApproved: j['planApproved'] as bool? ?? false,
    messages:
        (j['messages'] as List?)
            ?.map(
              (e) => ChatMessage.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList() ??
        <ChatMessage>[],
  );
}

/// Template perintah cepat.
class TemplateItem {
  String title;
  String prompt;

  TemplateItem({required this.title, required this.prompt});

  Map<String, dynamic> toJson() => {'title': title, 'prompt': prompt};

  factory TemplateItem.fromJson(Map<String, dynamic> j) => TemplateItem(
    title: j['title'] as String? ?? '',
    prompt: j['prompt'] as String? ?? '',
  );
}

/// Satu entri log error.
class LogEntry {
  String time;
  String message;

  LogEntry({required this.time, required this.message});

  Map<String, dynamic> toJson() => {'time': time, 'message': message};

  factory LogEntry.fromJson(Map<String, dynamic> j) => LogEntry(
    time: j['time'] as String? ?? '',
    message: j['message'] as String? ?? '',
  );
}

/// Satu profil provider (preset koneksi buatan user, bisa banyak).
class ProviderProfile {
  String name;
  String baseUrl;
  String apiKey;
  String model;
  String apiMode;

  ProviderProfile({
    required this.name,
    this.baseUrl = '',
    this.apiKey = '',
    this.model = '',
    this.apiMode = 'openai',
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'baseUrl': baseUrl,
    'apiKey': apiKey,
    'model': model,
    'apiMode': apiMode,
  };

  factory ProviderProfile.fromJson(Map<String, dynamic> j) => ProviderProfile(
    name: j['name'] as String? ?? 'Profil',
    baseUrl: j['baseUrl'] as String? ?? '',
    apiKey: j['apiKey'] as String? ?? '',
    model: j['model'] as String? ?? '',
    apiMode: j['apiMode'] as String? ?? 'openai',
  );
}

/// Pengaturan lengkap aplikasi.
class AppSettings {
  static const defaultPrompt =
      '''You are 402Company, an expert software engineering agent.
You work on files inside the user's workspace using the provided tools.
- Read a file before you modify it. Prefer small, precise edits over rewriting whole files.
- Use search_files / find_files to locate code instead of guessing.
- After making changes, briefly explain what you did and show important code in fenced code blocks.
- Reply in the same language the user writes in.
- Never invent file contents; always read them with tools first.
- You can also help create AI animation content (TikTok/Shorts style): when asked, produce scripts, storyboards, per-scene image/video prompts (English prompts + Indonesian script/dialog), voiceover lines, SRT subtitles, titles, captions and hashtags. Keep character descriptions word-for-word consistent across every scene.''';

  String apiMode; // 'openai' | 'anthropic'
  String baseUrl;
  String apiKey;
  String model;
  String systemPrompt;
  bool unrestricted;
  double temperature;
  int maxTokens;
  int maxSteps;
  bool autoApprove;
  bool planMode;
  bool creatorMode;
  bool darkMode;
  bool onboarded;
  String elevenLabsApiKey;
  String elevenLabsVoiceId;
  String elevenLabsModel;
  List<ProviderProfile> profiles;
  int activeProfile;
  String fallbackModel;
  double priceInputPer1M;
  double priceOutputPer1M;
  int contextLimit;
  int themeSeed;
  bool amoled;
  double chatFontScale;
  String appPin;
  String mcpUrl;
  String sttModel;
  String imageModel;
  List<TemplateItem> templates;
  List<LogEntry> logs;

  AppSettings({
    this.apiMode = 'openai',
    this.baseUrl = '',
    this.apiKey = '',
    this.model = '',
    this.systemPrompt = '',
    this.unrestricted = false,
    this.temperature = 0.7,
    this.maxTokens = 4096,
    this.maxSteps = 25,
    this.autoApprove = false,
    this.planMode = false,
    this.creatorMode = false,
    this.darkMode = true,
    this.onboarded = false,
    this.elevenLabsApiKey = '',
    this.elevenLabsVoiceId = '21m00Tcm4TlvDq8ikWAM',
    this.elevenLabsModel = 'eleven_multilingual_v2',
    List<ProviderProfile>? profiles,
    this.activeProfile = -1,
    this.fallbackModel = '',
    this.priceInputPer1M = 0,
    this.priceOutputPer1M = 0,
    this.contextLimit = 128000,
    this.themeSeed = 0xFF4F7CFF,
    this.amoled = false,
    this.chatFontScale = 1.0,
    this.appPin = '',
    this.mcpUrl = '',
    this.sttModel = 'whisper-1',
    this.imageModel = 'dall-e-3',
    List<TemplateItem>? templates,
    List<LogEntry>? logs,
  }) : profiles = profiles ?? <ProviderProfile>[],
       templates = templates ?? defaultTemplates(),
       logs = logs ?? <LogEntry>[];

  static List<TemplateItem> defaultTemplates() => [
    TemplateItem(
      title: 'Jelaskan kode',
      prompt: 'Jelaskan cara kerja kode/file yang sedang kita bahas, langkah demi langkah.',
    ),
    TemplateItem(title: 'Tulis fungsi', prompt: 'Tulis fungsi baru untuk: '),
    TemplateItem(
      title: 'Cari bug',
      prompt:
          'Cari bug atau masalah pada kode berikut dan sarankan perbaikannya: ',
    ),
    TemplateItem(
      title: 'Refactor',
      prompt: 'Refactor kode berikut agar lebih rapi dan mudah dibaca tanpa mengubah perilaku: ',
    ),
    TemplateItem(
      title: 'Buat test',
      prompt: 'Buatkan unit test untuk kode berikut: ',
    ),
    TemplateItem(
      title: '🎬 Script Animasi AI',
      prompt: 'Buatkan script + storyboard animasi pendek dari ide ini: \n\nGaya visual: \nGenre: \nTarget durasi: 60 detik, 8 scene. Dialog Bahasa Indonesia.',
    ),
    TemplateItem(
      title: '🎬 Prompt Video per Scene',
      prompt: 'Dari storyboard/script berikut, buatkan prompt video Bahasa Inggris SIAP PASTE (Kling/Runway/Hailuo) per scene + prompt gambar frame awal + negative prompt. Deskripsi karakter harus sama persis di semua scene: ',
    ),
    TemplateItem(
      title: '🎙️ Voiceover + SRT',
      prompt: 'Dari script berikut, buatkan naskah voiceover Bahasa Indonesia per scene dan subtitle lengkap format SRT yang siap diimport ke CapCut: ',
    ),
    TemplateItem(
      title: '🔥 Judul & Caption Viral',
      prompt: 'Buatkan 5 hook 3 detik pertama, 5 judul, caption TikTok + YouTube Shorts, dan 15 hashtag untuk video animasi bertema: ',
    ),
    TemplateItem(
      title: '🎙️ Konsep Narasi',
      prompt: 'Buatkan konsep narasi + naskah voiceover Bahasa Indonesia (hook kuat, alur, penutup + CTA) untuk konten bertema: ',
    ),
    TemplateItem(
      title: '✂️ Cari Momen Viral (Clipper)',
      prompt: 'Dari transkrip video panjang berikut, temukan 10 calon clip paling viral. Untuk tiap clip: rentang timestamp, kalimat hook, kenapa momen ini kuat, judul clip, caption + hashtag, dan saran ending loop. Transkrip: ',
    ),
    TemplateItem(
      title: '✂️ Script Clip 30-60 Detik',
      prompt: 'Ubah bagian transkrip berikut jadi script clip mandiri 30-60 detik: cold-open hook di detik pertama, subtitle per baris, teks di layar, dan CTA di akhir: ',
    ),
  ];

  /// Blok instruksi Mode Kreator (animasi AI + clipper), ditambah ke prompt.
  static const creatorPrompt = '''
CREATOR MODE ACTIVE: You are an AI animation content director and clipper for TikTok / Reels / Shorts.
- Animation: produce scripts, storyboards, per-scene image/video prompts (prompts in English, dialog/voiceover in Indonesian), voiceover lines, SRT subtitles, titles, captions and hashtags. Keep character descriptions word-for-word identical across scenes.
- Clipper: when given a transcript or long-video content, find the most viral-worthy moments: give clip candidates with timestamp ranges, the hook line, emotion, standalone clip title, caption, hashtags and a loop-friendly ending. Rewrite segments into cold-open 30-60s clip scripts when asked.
- File tools: create/read files only for creator outputs (kreator/ folder: scripts, prompts, SRT, clip notes). Do not edit unrelated code files unless the user explicitly asks.''';

  /// System prompt efektif.
  /// - Tanpa Batasan ON  : hanya system prompt milik user (boleh kosong).
  /// - Tanpa Batasan OFF : prompt default aplikasi + tambahan dari user,
  ///   plus blok Mode Kreator kalau creatorMode aktif.
  String get effectiveSystemPrompt {
    final u = systemPrompt.trim();
    if (unrestricted) return u;
    final base = u.isEmpty
        ? defaultPrompt
        : '$defaultPrompt\n\nAdditional instructions from the user:\n$u';
    return creatorMode ? '$base\n\n$creatorPrompt' : base;
  }

  /// Terapkan profil provider terpilih ke field koneksi aktif.
  void applyProfile(int i) {
    if (i < 0 || i >= profiles.length) return;
    final p = profiles[i];
    baseUrl = p.baseUrl;
    apiKey = p.apiKey;
    model = p.model;
    apiMode = p.apiMode;
    activeProfile = i;
  }

  /// Simpan field koneksi saat ini ke profil aktif (kalau ada).
  void saveToActiveProfile() {
    if (activeProfile < 0 || activeProfile >= profiles.length) return;
    final p = profiles[activeProfile];
    p.baseUrl = baseUrl;
    p.apiKey = apiKey;
    p.model = model;
    p.apiMode = apiMode;
  }

  /// Estimasi biaya satu pemakaian token (Rp), null kalau harga belum diisi.
  double? costRupiah(UsageData u) {
    if (priceInputPer1M <= 0 && priceOutputPer1M <= 0) return null;
    return (u.input * priceInputPer1M + u.output * priceOutputPer1M) / 1000000;
  }

  Map<String, dynamic> toJson() => {
    'apiMode': apiMode,
    'baseUrl': baseUrl,
    'apiKey': apiKey,
    'model': model,
    'systemPrompt': systemPrompt,
    'unrestricted': unrestricted,
    'temperature': temperature,
    'maxTokens': maxTokens,
    'maxSteps': maxSteps,
    'autoApprove': autoApprove,
    'planMode': planMode,
    'creatorMode': creatorMode,
    'elevenLabsApiKey': elevenLabsApiKey,
    'elevenLabsVoiceId': elevenLabsVoiceId,
    'elevenLabsModel': elevenLabsModel,
    'profiles': profiles.map((e) => e.toJson()).toList(),
    'activeProfile': activeProfile,
    'fallbackModel': fallbackModel,
    'priceInputPer1M': priceInputPer1M,
    'priceOutputPer1M': priceOutputPer1M,
    'contextLimit': contextLimit,
    'themeSeed': themeSeed,
    'amoled': amoled,
    'chatFontScale': chatFontScale,
    'appPin': appPin,
    'mcpUrl': mcpUrl,
    'sttModel': sttModel,
    'imageModel': imageModel,
    'darkMode': darkMode,
    'onboarded': onboarded,
    'templates': templates.map((e) => e.toJson()).toList(),
    'logs': logs.map((e) => e.toJson()).toList(),
  };

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
    apiMode: j['apiMode'] as String? ?? 'openai',
    baseUrl: j['baseUrl'] as String? ?? '',
    apiKey: j['apiKey'] as String? ?? '',
    model: j['model'] as String? ?? '',
    systemPrompt: j['systemPrompt'] as String? ?? '',
    unrestricted: j['unrestricted'] as bool? ?? false,
    temperature: (j['temperature'] as num?)?.toDouble() ?? 0.7,
    maxTokens: (j['maxTokens'] as num?)?.toInt() ?? 4096,
    maxSteps: (j['maxSteps'] as num?)?.toInt() ?? 25,
    autoApprove: j['autoApprove'] as bool? ?? false,
    planMode: j['planMode'] as bool? ?? false,
    creatorMode: j['creatorMode'] as bool? ?? false,
    elevenLabsApiKey: j['elevenLabsApiKey'] as String? ?? '',
    elevenLabsVoiceId:
        j['elevenLabsVoiceId'] as String? ?? '21m00Tcm4TlvDq8ikWAM',
    elevenLabsModel:
        j['elevenLabsModel'] as String? ?? 'eleven_multilingual_v2',
    profiles: (j['profiles'] as List?)
        ?.whereType<Map<String, dynamic>>()
        .map(ProviderProfile.fromJson)
        .toList(),
    activeProfile: (j['activeProfile'] as num?)?.toInt() ?? -1,
    fallbackModel: j['fallbackModel'] as String? ?? '',
    priceInputPer1M: (j['priceInputPer1M'] as num?)?.toDouble() ?? 0,
    priceOutputPer1M: (j['priceOutputPer1M'] as num?)?.toDouble() ?? 0,
    contextLimit: (j['contextLimit'] as num?)?.toInt() ?? 128000,
    themeSeed: (j['themeSeed'] as num?)?.toInt() ?? 0xFF4F7CFF,
    amoled: j['amoled'] as bool? ?? false,
    chatFontScale: (j['chatFontScale'] as num?)?.toDouble() ?? 1.0,
    appPin: j['appPin'] as String? ?? '',
    mcpUrl: j['mcpUrl'] as String? ?? '',
    sttModel: j['sttModel'] as String? ?? 'whisper-1',
    imageModel: j['imageModel'] as String? ?? 'dall-e-3',
    darkMode: j['darkMode'] as bool? ?? true,
    onboarded: j['onboarded'] as bool? ?? false,
    templates:
        (j['templates'] as List?)
            ?.map(
              (e) => TemplateItem.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList() ??
        defaultTemplates(),
    logs:
        (j['logs'] as List?)
            ?.map((e) => LogEntry.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList() ??
        <LogEntry>[],
  );
}

/// Preset provider yang tersedia saat onboarding.
class ProviderPreset {
  final String name;
  final String baseUrl;
  final String apiMode;

  const ProviderPreset(this.name, this.baseUrl, this.apiMode);
}

const List<ProviderPreset> kProviderPresets = [
  ProviderPreset('OpenAI', 'https://api.openai.com', 'openai'),
  ProviderPreset('DeepSeek', 'https://api.deepseek.com', 'openai'),
  ProviderPreset('Groq', 'https://api.groq.com/openai', 'openai'),
  ProviderPreset('OpenRouter', 'https://openrouter.ai/api/v1', 'openai'),
  ProviderPreset('NVIDIA', 'https://integrate.api.nvidia.com/v1', 'openai'),
  ProviderPreset('Ollama', 'http://localhost:11434', 'openai'),
  ProviderPreset('Anthropic', 'https://api.anthropic.com', 'anthropic'),
];

/// Label Indonesia untuk nama tool.
String toolLabel(String name) {
  switch (name) {
    case 'list_files':
      return 'Daftar file';
    case 'read_file':
      return 'Baca file';
    case 'write_file':
      return 'Tulis file';
    case 'edit_file':
      return 'Edit file';
    case 'delete_file':
      return 'Hapus file';
    case 'create_folder':
      return 'Buat folder';
    case 'search_files':
      return 'Cari teks';
    case 'find_files':
      return 'Cari file';
    case 'propose_plan':
      return 'Usulan rencana';
    case 'delegate_task':
      return 'Sub-agent (Hermes)';
    default:
      return name;
  }
}
