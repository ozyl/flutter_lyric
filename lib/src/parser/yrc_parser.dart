import 'dart:convert';

import '../model/lyric_document.dart' show LyricDocument, LyricLine, LyricWord;

import 'lrc_parser.dart';
import 'lyric_parser.dart' show LyricParser;
import 'parser_utils.dart';

class YrcParser extends LyricParser {
  static final _lineHeader = RegExp(r'^\[(\d+),(\d+)\]');

  @override
  bool canParse(String mainLyric) => splitLyricLines(mainLyric)
      .any((line) => timedFormat(line) == TimedFormat.yrc);

  @override
  LyricDocument parse(String mainLyric, {String? translationLyric}) {
    final idTags = <String, String>{};
    final translationMap = LrcParser.extractTranslationMap(translationLyric);
    final lines = <LyricLine>[];
    for (final line in splitLyricLines(mainLyric)) {
      final tagInfo = extractLyricTag(line);
      if (tagInfo != null) {
        idTags[tagInfo.tag] = tagInfo.value;
        continue;
      }
      final jsonLine = _extractJsonLine(line, translationMap);
      if (jsonLine != null) {
        lines.add(jsonLine);
        continue;
      }
      final timedLine = _extractTimedLine(line, translationMap);
      if (timedLine != null) {
        lines.add(timedLine);
      }
    }
    return LyricDocument(lines: lines, tags: idTags);
  }

  LyricLine? _extractJsonLine(
    String line,
    Map<int, String> translationMap,
  ) {
    final trimmed = line.trimLeft();
    if (!trimmed.startsWith('{')) return null;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is! Map) return null;
      final t = decoded['t'];
      final c = decoded['c'];
      if (t is! num || c is! List) return null;
      if (t < -maxLyricMilliseconds || t > maxLyricMilliseconds) return null;
      final text = c
          .whereType<Map<String, dynamic>>()
          .map((item) => item['tx'])
          .whereType<String>()
          .join();
      if (text.isEmpty) return null;
      final start = Duration(milliseconds: t.toInt());
      return LyricLine(
        start: start,
        text: text,
        translation: LrcParser.findTranslation(
          translationMap,
          start.inMilliseconds,
          10,
        ),
      );
    } catch (_) {
      return null;
    }
  }

  LyricLine? _extractTimedLine(
    String line,
    Map<int, String> translationMap,
  ) {
    final header = _lineHeader.firstMatch(line);
    if (header == null) return null;
    final startMs = parseLyricMilliseconds(header[1]!);
    if (startMs == null) return null;
    final durationMs = parseLyricMilliseconds(header[2]!, base: startMs);
    if (durationMs == null) return null;
    // Only a complete timing marker closes a word. Keep literal parentheses.
    final markers = yrcSyllable.allMatches(line, header.end).toList();
    final words = <LyricWord>[];
    final text = StringBuffer();
    for (var i = 0; i < markers.length; i++) {
      final match = markers[i];
      final wordStart = parseLyricMilliseconds(match[1]!);
      if (wordStart == null) continue;
      final wordDur = parseLyricMilliseconds(match[2]!, base: wordStart);
      if (wordDur == null) continue;
      final end = i + 1 < markers.length ? markers[i + 1].start : line.length;
      final wordText = line.substring(match.end, end);
      text.write(wordText);
      words.add(LyricWord(
        text: wordText,
        start: Duration(milliseconds: wordStart),
        end: Duration(milliseconds: wordStart + wordDur),
      ));
    }
    if (words.isEmpty) return null;
    final start = Duration(milliseconds: startMs);
    final end = start + Duration(milliseconds: durationMs);
    // A singer label may also be QRC text containing a literal triple.
    if (markers.first.start > header.end &&
        words.every((word) => word.start < start || word.start > end) &&
        timedFormat(line, header) == TimedFormat.qrc) {
      return null;
    }
    return LyricLine(
      start: start,
      end: end,
      text: text.toString(),
      words: words,
      translation: LrcParser.findTranslation(
        translationMap,
        start.inMilliseconds,
        10,
      ),
    );
  }
}
