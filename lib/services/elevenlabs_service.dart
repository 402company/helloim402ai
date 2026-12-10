import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// ElevenLabs text-to-speech -> MP3 bytes.
/// Dipakai ulang oleh tab 402XXX (Narasi) dan mode Belajar Bahasa.
class ElevenLabsService {
  static Future<Uint8List> synthesize({
    required String apiKey,
    required String voiceId,
    required String text,
    required String modelId,
    double stability = 0.5,
    double similarityBoost = 0.75,
  }) async {
    final uri = Uri.parse(
      'https://api.elevenlabs.io/v1/text-to-speech/$voiceId',
    );
    final req = http.Request('POST', uri);
    req.headers['xi-api-key'] = apiKey;
    req.headers['Content-Type'] = 'application/json';
    req.headers['Accept'] = 'audio/mpeg';
    req.body =
        '{"model_id":"$modelId","text":${httpJsonString(text)},'
        '"voice_settings":{"stability":$stability,"similarity_boost":$similarityBoost}}';
    final resp = await http.Response.fromStream(
      await req.send().timeout(const Duration(seconds: 120)),
    );
    if (resp.statusCode != 200) {
      throw HttpException('ElevenLabs HTTP ${resp.statusCode}: ${resp.body}');
    }
    return resp.bodyBytes;
  }
}

String httpJsonString(String s) {
  final buf = StringBuffer('"');
  for (final unit in s.codeUnits) {
    if (unit == 0x22) {
      buf.write(r'\"');
    } else if (unit == 0x5C) {
      buf.write(r'\\');
    } else if (unit == 0x0A) {
      buf.write(r'\n');
    } else if (unit == 0x0D) {
      buf.write(r'\r');
    } else if (unit == 0x09) {
      buf.write(r'\t');
    } else if (unit < 0x20) {
      buf.write('\\u${unit.toRadixString(16).padLeft(4, '0')}');
    } else {
      buf.writeCharCode(unit);
    }
  }
  buf.write('"');
  return buf.toString();
}
