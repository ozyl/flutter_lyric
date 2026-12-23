import 'dart:convert';

import '../model/lyric_document.dart' show LyricDocument, LyricLine, LyricWord;
import 'lrc_parser.dart';
import 'lyric_parser.dart' show LyricParser;
import 'parser_utils.dart';

/// Plain-text KuGou KRC. Word offsets are relative to the line start.
class KrcParser extends LyricParser {
  static final _header = RegExp(r'^\[(\d+),(\d+)\][ \t]*');
  static final _word = RegExp(r'<(\d+),(\d+),\d+>');
  // QRC and YRC use the same line header. Check the first word marker too.
  static final _timedLine =
      RegExp(_header.pattern + _word.pattern, multiLine: true);

  @override
  bool canParse(String mainLyric) =>
      _timedLine.hasMatch(stripLyricBom(mainLyric));

  @override
  LyricDocument parse(String mainLyric, {String? translationLyric}) {
    final tags = <String, String>{};
    final headers = <RegExpMatch>[];
    for (final line in splitLyricLines(mainLyric)) {
      final tag = extractLyricTag(line);
      if (tag != null) {
        tags[tag.tag] = tag.value;
        continue;
      }
      final header = _header.firstMatch(line);
      if (header != null) headers.add(header);
    }

    // Every line header occupies a translation row, including empty entries.
    // Match them in the source order, before document sorting.
    final embedded = _translations(tags['language']);
    final external = LrcParser.extractTranslationMap(translationLyric);
    final lines = <LyricLine>[];
    for (var i = 0; i < headers.length; i++) {
      final header = headers[i];
      final start = int.tryParse(header.group(1)!);
      final duration = int.tryParse(header.group(2)!);
      if (start == null || duration == null) continue;
      final words = _parseWords(header, start);
      if (words.isEmpty) continue;
      lines.add(LyricLine(
        start: Duration(milliseconds: start),
        end: Duration(milliseconds: start + duration),
        text: words.map((word) => word.text).join(),
        words: words,
        translation: LrcParser.findTranslation(external, start, 10) ??
            (i < embedded.length ? embedded[i] : null),
      ));
    }
    return LyricDocument(lines: lines, tags: tags);
  }

  static List<LyricWord> _parseWords(RegExpMatch header, int lineStart) {
    final line = header.input;
    final markers = _word.allMatches(line, header.end).toList();
    if (markers.isEmpty || markers.first.start != header.end) return const [];
    final words = <LyricWord>[];
    for (var i = 0; i < markers.length; i++) {
      final marker = markers[i];
      final offset = int.tryParse(marker.group(1)!);
      final duration = int.tryParse(marker.group(2)!);
      if (offset == null || duration == null) continue;
      final end = i + 1 < markers.length ? markers[i + 1].start : line.length;
      words.add(LyricWord(
        text: line.substring(marker.end, end),
        start: Duration(milliseconds: lineStart + offset),
        end: Duration(milliseconds: lineStart + offset + duration),
      ));
    }
    return words;
  }

  static List<String?> _translations(String? encoded) {
    if (encoded == null) return const [];
    try {
      final data = jsonDecode(utf8.decode(base64Decode(encoded.trim())));
      if (data is! Map<String, dynamic>) return const [];
      final content = data['content'];
      if (content is! List<dynamic>) return const [];
      for (final track in content.whereType<Map<String, dynamic>>()) {
        // Type 0 contains pronunciations. Type 1 is the translated text.
        if (track['type'] != 1) continue;
        final rows = track['lyricContent'];
        if (rows is! List<dynamic>) continue;
        return rows.map<String?>((row) {
          if (row is! List<dynamic>) return null;
          final text = row.whereType<String>().join();
          return text.isEmpty || text == '//' ? null : text;
        }).toList();
      }
    } on FormatException {
      // An invalid optional language tag should not discard the main lyrics.
    }
    return const [];
  }
}
