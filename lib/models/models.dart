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
  bool darkMode;
  bool onboarded;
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
    this.darkMode = true,
    this.onboarded = false,
    List<TemplateItem>? templates,
    List<LogEntry>? logs,
  }) : templates = templates ?? defaultTemplates(),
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
  ];

  /// System prompt efektif.
  /// - Tanpa Batasan ON  : hanya system prompt milik user (boleh kosong).
  /// - Tanpa Batasan OFF : prompt default aplikasi + tambahan dari user.
  String get effectiveSystemPrompt {
    final u = systemPrompt.trim();
    if (unrestricted) return u;
    if (u.isEmpty) return defaultPrompt;
    return '$defaultPrompt\n\nAdditional instructions from the user:\n$u';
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
    default:
      return name;
  }
}
