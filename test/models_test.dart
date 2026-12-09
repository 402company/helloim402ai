import 'dart:convert';

import 'package:codeagent/models/models.dart';
import 'package:codeagent/services/session_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppSettings', () {
    test('roundtrip JSON', () {
      final s = AppSettings()
        ..apiMode = 'anthropic'
        ..baseUrl = 'https://api.anthropic.com'
        ..apiKey = 'sk-test'
        ..model = 'claude-sonnet-4-5'
        ..systemPrompt = 'kamu pembantu'
        ..unrestricted = true
        ..temperature = 1.2
        ..maxTokens = 8192
        ..maxSteps = 40
        ..autoApprove = true
        ..planMode = true
        ..darkMode = false
        ..onboarded = true;
      s.logs.add(LogEntry(time: '2026-01-01 00:00:00', message: 'err'));
      s.templates.add(TemplateItem(title: 'T', prompt: 'P'));

      final back = AppSettings.fromJson(
        jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>,
      );
      expect(back.apiMode, 'anthropic');
      expect(back.baseUrl, 'https://api.anthropic.com');
      expect(back.apiKey, 'sk-test');
      expect(back.model, 'claude-sonnet-4-5');
      expect(back.unrestricted, isTrue);
      expect(back.temperature, 1.2);
      expect(back.maxTokens, 8192);
      expect(back.maxSteps, 40);
      expect(back.autoApprove, isTrue);
      expect(back.planMode, isTrue);
      expect(back.darkMode, isFalse);
      expect(back.onboarded, isTrue);
      expect(back.logs.length, 1);
      expect(back.templates.last.title, 'T');
    });

    test('system prompt sesuai toggle tanpa batasan', () {
      final s = AppSettings(systemPrompt: 'instruksi user', unrestricted: true);
      expect(s.effectiveSystemPrompt, 'instruksi user');

      final off = AppSettings(systemPrompt: 'instruksi user');
      expect(off.effectiveSystemPrompt, contains(AppSettings.defaultPrompt));
      expect(off.effectiveSystemPrompt, contains('instruksi user'));

      final kosong = AppSettings(unrestricted: true);
      expect(kosong.effectiveSystemPrompt, isEmpty);
    });
  });

  group('ChatMessage', () {
    test('roundtrip pesan user dengan gambar & file', () {
      final m = ChatMessage.user(
        text: 'halo',
        images: [ImgAttach(data: 'AAAA', mime: 'image/png')],
        files: [FileAttach(path: 'a.dart', content: 'void main() {}')],
      );
      final back = ChatMessage.fromJson(
        jsonDecode(jsonEncode(m.toJson())) as Map<String, dynamic>,
      );
      expect(back.role, 'user');
      expect(back.text, 'halo');
      expect(back.images.single.mime, 'image/png');
      expect(back.files.single.path, 'a.dart');
    });

    test('roundtrip assistant dengan tool call + usage', () {
      final m = ChatMessage.assistant()
        ..text = 'saya baca dulu'
        ..proposals.add(
          ToolProposal(id: 'call_1', name: 'read_file', args: '{"path":"x"}'),
        )
        ..usage = UsageData(input: 100, output: 50);
      final back = ChatMessage.fromJson(
        jsonDecode(jsonEncode(m.toJson())) as Map<String, dynamic>,
      );
      expect(back.proposals.single.name, 'read_file');
      expect(back.usage!.input, 100);
      expect(back.usage!.total, 150);
    });

    test('roundtrip pesan tool dengan plan & diff', () {
      final m =
          ChatMessage.toolResult(toolCallId: 'call_9', toolName: 'propose_plan')
            ..toolStatus = 'pending'
            ..plan = PlanData(steps: ['langkah 1', 'langkah 2'])
            ..diff = [DiffLine('-', 'lama'), DiffLine('+', 'baru')];
      final back = ChatMessage.fromJson(
        jsonDecode(jsonEncode(m.toJson())) as Map<String, dynamic>,
      );
      expect(back.toolStatus, 'pending');
      expect(back.plan!.steps.length, 2);
      expect(back.diff!.length, 2);
    });
  });

  group('Session', () {
    test('roundtrip dengan beberapa pesan', () {
      final s = Session.empty()
        ..title = 'Sesi tes'
        ..planApproved = true
        ..messages.add(ChatMessage.user(text: 'hi'))
        ..messages.add(ChatMessage.assistant()..text = 'halo');
      final back = Session.fromJson(
        jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>,
      );
      expect(back.title, 'Sesi tes');
      expect(back.planApproved, isTrue);
      expect(back.messages.length, 2);
      expect(back.messages.last.role, 'assistant');
    });

    test('sanitize membuang proposal tanpa hasil', () {
      final s = Session.empty();
      final a = ChatMessage.assistant()
        ..proposals.add(ToolProposal(id: 'x', name: 'write_file'));
      s.messages.add(a);
      // tool tidak ada -> proposal harus dibuang
      SessionStore.sanitize(s);
      expect(s.messages.single.proposals, isEmpty);
    });

    test('sanitize mempertahankan proposal yang sudah punya hasil', () {
      final s = Session.empty();
      final a = ChatMessage.assistant()
        ..proposals.add(ToolProposal(id: 'x', name: 'read_file'));
      s.messages.add(a);
      s.messages.add(
        ChatMessage.toolResult(toolCallId: 'x', toolName: 'read_file')
          ..toolStatus = 'done',
      );
      SessionStore.sanitize(s);
      expect(s.messages.first.proposals.length, 1);
      expect(s.messages.length, 2);
    });
  });
}
