import 'dart:convert';

import '../models/models.dart';

/// Skema tool yang dikirim ke model.
List<Map<String, dynamic>> buildTools(
  AppSettings s, {
  required bool includePlan,
}) {
  final defs = <Map<String, dynamic>>[
    {
      'name': 'list_files',
      'description': 'List files and folders inside a workspace directory. Use empty path for workspace root.',
      'schema': {
        'type': 'object',
        'properties': {
          'path': {
            'type': 'string',
            'description': 'Relative folder path, empty for root',
          },
        },
        'required': <String>[],
      },
    },
    {
      'name': 'read_file',
      'description': 'Read the full content of a text file in the workspace.',
      'schema': {
        'type': 'object',
        'properties': {
          'path': {'type': 'string', 'description': 'Relative file path'},
        },
        'required': ['path'],
      },
    },
    {
      'name': 'write_file',
      'description': 'Create a new file or completely overwrite an existing file with the given content. The user may be asked to approve first.',
      'schema': {
        'type': 'object',
        'properties': {
          'path': {'type': 'string', 'description': 'Relative file path'},
          'content': {'type': 'string', 'description': 'Full file content'},
        },
        'required': ['path', 'content'],
      },
    },
    {
      'name': 'edit_file',
      'description': 'Replace exact text inside a file. old_text must match the current file content exactly.',
      'schema': {
        'type': 'object',
        'properties': {
          'path': {'type': 'string', 'description': 'Relative file path'},
          'old_text': {'type': 'string', 'description': 'Exact text to find'},
          'new_text': {'type': 'string', 'description': 'Replacement text'},
        },
        'required': ['path', 'old_text', 'new_text'],
      },
    },
    {
      'name': 'delete_file',
      'description': 'Delete a file or a folder with all its contents. The user may be asked to approve first.',
      'schema': {
        'type': 'object',
        'properties': {
          'path': {'type': 'string', 'description': 'Relative path'},
        },
        'required': ['path'],
      },
    },
    {
      'name': 'create_folder',
      'description': 'Create a folder including parent folders.',
      'schema': {
        'type': 'object',
        'properties': {
          'path': {'type': 'string', 'description': 'Relative folder path'},
        },
        'required': ['path'],
      },
    },
    {
      'name': 'search_files',
      'description': 'Search text inside workspace files. Returns matches as path:line:content.',
      'schema': {
        'type': 'object',
        'properties': {
          'query': {'type': 'string', 'description': 'Text or regex to search'},
          'path': {
            'type': 'string',
            'description': 'Optional folder to restrict the search',
          },
          'regex': {
            'type': 'boolean',
            'description': 'Treat query as regular expression',
          },
        },
        'required': ['query'],
      },
    },
    {
      'name': 'find_files',
      'description':
          'Find files by name pattern. Supports wildcard * (example: *.dart).',
      'schema': {
        'type': 'object',
        'properties': {
          'pattern': {
            'type': 'string',
            'description': 'Filename pattern with optional * wildcards',
          },
        },
        'required': ['pattern'],
      },
    },
    {
      'name': 'fetch_url',
      'description': 'Open a web page URL and return its readable text content. Use to read docs, articles, GitHub pages, or API references.',
      'schema': {
        'type': 'object',
        'properties': {
          'url': {
            'type': 'string',
            'description': 'Full URL to open (http/https)',
          },
        },
        'required': ['url'],
      },
    },
    {
      'name': 'search_web',
      'description': 'Search the web (DuckDuckGo) and return top results with titles, links and snippets. Use to find current information, errors, or references.',
      'schema': {
        'type': 'object',
        'properties': {
          'query': {'type': 'string', 'description': 'Search query'},
        },
        'required': ['query'],
      },
    },
    {
      'name': 'delegate_task',
      'description': 'Spawn a focused sub-agent to complete a self-contained subtask (analysis, drafting, comparing options, summarizing findings) and return its answer. Use for parallelizable side work; the sub-agent has no file tools, give it all needed context in the task/context fields.',
      'schema': {
        'type': 'object',
        'properties': {
          'task': {
            'type': 'string',
            'description':
                'The subtask to complete, phrased as a standalone instruction',
          },
          'context': {
            'type': 'string',
            'description': 'Optional background/material the sub-agent needs (file contents, data, constraints)',
          },
        },
        'required': ['task'],
      },
    },
  ];

  if (includePlan) {
    defs.add({
      'name': 'propose_plan',
      'description': 'Propose a clear step-by-step plan for the user to approve BEFORE making any changes. Call this first when plan mode is active.',
      'schema': {
        'type': 'object',
        'properties': {
          'steps': {
            'type': 'array',
            'items': {'type': 'string'},
            'description': 'Ordered list of plan steps',
          },
        },
        'required': ['steps'],
      },
    });
  }

  final toolDefs = defs;

  final mode = apiModeFromString(s.apiMode);
  if (mode == ApiMode.openai) {
    return toolDefs
        .map(
          (d) => {
            'type': 'function',
            'function': {
              'name': d['name'],
              'description': d['description'],
              'parameters': d['schema'],
            },
          },
        )
        .toList();
  }
  return toolDefs
      .map(
        (d) => {
          'name': d['name'],
          'description': d['description'],
          'input_schema': d['schema'],
        },
      )
      .toList();
}

Set<String> _resolvedToolIds(List<ChatMessage> msgs) {
  final ids = <String>{};
  for (final m in msgs) {
    if (m.role == 'tool' && m.toolCallId != null) {
      ids.add(m.toolCallId!);
    }
  }
  return ids;
}

List<ToolProposal> _resolvedProposals(ChatMessage m, Set<String> resolved) =>
    m.proposals.where((p) => resolved.contains(p.id)).toList();

Map<String, dynamic> _userContent(ChatMessage m) {
  if (m.images.isEmpty && m.files.isEmpty) return {'text': m.text};
  final parts = <Map<String, dynamic>>[];
  final buf = StringBuffer();
  for (final f in m.files) {
    buf.writeln('<file path="${f.path}">');
    buf.writeln(f.content);
    buf.writeln('</file>');
    buf.writeln();
  }
  if (m.text.isNotEmpty) buf.write(m.text);
  parts.add({'type': 'text', 'text': buf.toString()});
  for (final img in m.images) {
    parts.add({
      'type': 'image_url',
      'image_url': {'url': 'data:${img.mime};base64,${img.data}'},
    });
  }
  return {'parts': parts};
}

/// Bangun daftar pesan untuk API OpenAI-compatible.
List<Map<String, dynamic>> buildOpenAiMessages(
  List<ChatMessage> msgs,
  String system,
) {
  final resolved = _resolvedToolIds(msgs);
  final out = <Map<String, dynamic>>[];
  if (system.trim().isNotEmpty) {
    out.add({'role': 'system', 'content': system});
  }
  for (final m in msgs) {
    switch (m.role) {
      case 'user':
        final c = _userContent(m);
        if (c.containsKey('parts')) {
          out.add({'role': 'user', 'content': c['parts']});
        } else {
          out.add({'role': 'user', 'content': m.text});
        }
        break;
      case 'assistant':
        final ps = _resolvedProposals(m, resolved);
        if (ps.isEmpty) {
          if (m.text.trim().isNotEmpty) {
            out.add({'role': 'assistant', 'content': m.text});
          }
        } else {
          out.add({
            'role': 'assistant',
            if (m.text.isNotEmpty) 'content': m.text,
            'tool_calls': ps
                .map(
                  (p) => {
                    'id': p.id,
                    'type': 'function',
                    'function': {
                      'name': p.name,
                      'arguments': p.args.isEmpty ? '{}' : p.args,
                    },
                  },
                )
                .toList(),
          });
        }
        break;
      case 'tool':
        if (m.toolCallId == null) break;
        var text = m.text;
        if (text.trim().isEmpty) text = '(no output)';
        out.add({
          'role': 'tool',
          'tool_call_id': m.toolCallId,
          'content': text,
        });
        break;
      default:
        break;
    }
  }
  return out;
}

/// Bangun daftar pesan untuk API Anthropic.
List<Map<String, dynamic>> buildAnthropicMessages(List<ChatMessage> msgs) {
  final resolved = _resolvedToolIds(msgs);
  final raw = <Map<String, dynamic>>[];

  for (final m in msgs) {
    switch (m.role) {
      case 'user':
        final blocks = <Map<String, dynamic>>[];
        final c = _userContent(m);
        if (c.containsKey('parts')) {
          blocks.addAll(
            (c['parts'] as List).map(
              (e) => Map<String, dynamic>.from(e as Map),
            ),
          );
        } else {
          blocks.add({'type': 'text', 'text': m.text});
        }
        if (blocks.isNotEmpty) {
          raw.add({'role': 'user', 'content': blocks});
        }
        break;
      case 'assistant':
        final blocks = <Map<String, dynamic>>[];
        if (m.text.trim().isNotEmpty) {
          blocks.add({'type': 'text', 'text': m.text});
        }
        for (final p in _resolvedProposals(m, resolved)) {
          dynamic input = <String, dynamic>{};
          try {
            final decoded = jsonDecode(p.args.isEmpty ? '{}' : p.args);
            if (decoded is Map<String, dynamic>) input = decoded;
          } catch (_) {
            input = <String, dynamic>{};
          }
          blocks.add({
            'type': 'tool_use',
            'id': p.id,
            'name': p.name,
            'input': input,
          });
        }
        if (blocks.isNotEmpty) {
          raw.add({'role': 'assistant', 'content': blocks});
        }
        break;
      case 'tool':
        if (m.toolCallId == null) break;
        var text = m.text;
        if (text.trim().isEmpty) text = '(no output)';
        raw.add({
          'role': 'user',
          'content': [
            {
              'type': 'tool_result',
              'tool_use_id': m.toolCallId,
              'content': text,
              if (m.toolStatus == 'error') 'is_error': true,
            },
          ],
        });
        break;
      default:
        break;
    }
  }
  return _mergeConsecutive(raw);
}

/// Gabungkan pesan berurutan dengan role yang sama (syarat Anthropic).
List<Map<String, dynamic>> _mergeConsecutive(List<Map<String, dynamic>> msgs) {
  final out = <Map<String, dynamic>>[];
  for (final m in msgs) {
    if (out.isNotEmpty && out.last['role'] == m['role']) {
      final lastContent = out.last['content'];
      final newContent = m['content'];
      if (lastContent is List && newContent is List) {
        out.last['content'] = [...lastContent, ...newContent];
      } else if (lastContent is String && newContent is String) {
        out.last['content'] = '$lastContent\n$newContent';
      } else if (lastContent is String && newContent is List) {
        out.last['content'] = [
          {'type': 'text', 'text': lastContent},
          ...newContent,
        ];
      } else if (lastContent is List && newContent is String) {
        out.last['content'] = [
          ...lastContent,
          {'type': 'text', 'text': newContent},
        ];
      }
    } else {
      out.add(m);
    }
  }
  return out;
}
