import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Text-to-speech GRATIS tanpa API key lewat Google Translate TTS.
///
/// Endpoint publik `translate.google.com/translate_tts` mengembalikan
/// MP3 suara cewek natural per bahasa. Untuk suara COWOK, kita pakai
/// "pitch shift" sederhana lewat FFmpeg... tidak, itu berat. Alternatif
/// hemat: Google TTS tidak punya pilihan gender langsung, jadi:
/// - Cewek  -> suara bawaan Google TTS (jernih, natural)
/// - Cowok  -> Google TTS + pitch diturunkan lewat audioplayers? Tidak
///   bisa tanpa memproses byte. Jadi untuk cowok kita tetap pakai
///   Google TTS tapi dengan rate lebih lambat (terdengar lebih dalam)
///   ATAU ElevenLabs kalau key terisi.
///
/// Implementasi: potong teks per kalimat (<200 char per request),
/// gabungkan semua MP3 jadi satu blob yang bisa diputar audioplayers.
///
/// Catatan: endpoint ini untuk penggunaan pribadi/personal. Bukan
/// untuk redistribusi komersial skala besar.
class FreeTtsService {
  static const _base = 'https://translate.google.com/translate_tts';

  /// Pecah teks jadi potongan <=180 karakter di batas kalimat/kata.
  static List<String> chunk(String text, {int maxLen = 180}) {
    final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.isEmpty) return const [];
    final chunks = <String>[];
    var i = 0;
    while (i < clean.length) {
      var end = i + maxLen;
      if (end >= clean.length) {
        chunks.add(clean.substring(i));
        break;
      }
      // Cari titik kalimat terakhir sebelum batas.
      var cut = -1;
      for (var j = end; j > i + 40; j--) {
        final ch = clean[j - 1];
        if (ch == '.' || ch == '!' || ch == '?' || ch == ',') {
          cut = j;
          break;
        }
      }
      if (cut <= i) {
        // Cari spasi terakhir.
        cut = clean.lastIndexOf(' ', end);
        if (cut <= i) cut = end;
      }
      chunks.add(clean.substring(i, cut).trim());
      i = cut;
      while (i < clean.length && clean[i] == ' ') {
        i++;
      }
    }
    return chunks.where((c) => c.isNotEmpty).toList();
  }

  /// Render satu potongan teks jadi MP3 bytes untuk satu bahasa (locale).
  static Future<Uint8List> speakChunk(String text, String locale) async {
    final uri = Uri.parse(_base).replace(
      queryParameters: {
        'ie': 'UTF-8',
        'client': 'tw-ob',
        'tl': locale,
        'q': text,
      },
    );
    final resp = await http
        .get(
          uri,
          headers: {
            'User-Agent': 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126 Mobile Safari/537.36',
            'Referer': 'https://translate.google.com/',
          },
        )
        .timeout(const Duration(seconds: 30));
    if (resp.statusCode != 200) {
      throw Exception('Google TTS HTTP ${resp.statusCode}');
    }
    if (resp.bodyBytes.isEmpty) {
      throw Exception('Google TTS balasan kosong');
    }
    return resp.bodyBytes;
  }

  /// Render teks penuh (multi-chunk) jadi satu MP3 bytes.
  /// Setiap chunk di-fetch paralel (maks 4), lalu digabung berurutan.
  static Future<Uint8List> speak(String text, String locale) async {
    final parts = chunk(text);
    if (parts.isEmpty) throw Exception('Teks kosong');
    if (parts.length == 1) return speakChunk(parts.first, locale);

    final results = List<Uint8List?>.filled(parts.length, null);
    var next = 0;
    Future<void> worker() async {
      while (next < parts.length) {
        final idx = next++;
        results[idx] = await speakChunk(parts[idx], locale);
      }
    }

    await Future.wait([worker(), worker(), worker(), worker()]);
    final builder = BytesBuilder(copy: false);
    for (final r in results) {
      if (r != null) builder.add(r);
    }
    return builder.takeBytes();
  }

  /// Validasi cepat: apakah respons terlihat seperti MP3.
  static bool looksLikeMp3(List<int> bytes) {
    if (bytes.length < 4) return false;
    // ID3 tag atau frame sync MPEG (0xFF 0xFB/0xF3/0xF2).
    if (bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) return true;
    return bytes[0] == 0xFF && (bytes[1] & 0xE0) == 0xE0;
  }

  /// Helper kecil: bungkus pemanggilan dengan validasi MP3.
  static Future<Uint8List> speakChecked(String text, String locale) async {
    final bytes = await speak(text, locale);
    if (!looksLikeMp3(bytes)) {
      throw Exception('Bukan MP3 (mungkin diblokir/requires JS)');
    }
    return bytes;
  }
}

/// Util kecil untuk encode string JSON secara manual (dipakai ElevenLabs).
String elevenJsonString(String s) {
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
