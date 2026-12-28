import '../model/lyric_document.dart' show LyricDocument, LyricLine, LyricWord;
import 'lrc_parser.dart';
import 'lyric_parser.dart' show LyricParser;
import 'parser_utils.dart';

final lylDeclaration = RegExp(r'^\[type:[ \t]*Lyricify[ \t]*Lines[ \t]*\]',
    multiLine: true, caseSensitive: false);

bool isLylRange(Match match) {
  final start = parseLyricMilliseconds(match[1]!);
  final end = parseLyricMilliseconds(match[2]!);
  return start != null && end != null && end > start;
}

/// Lyricify Syllable. The leading property selects a vocal part and side,
/// which the current lyric model does not expose.
class LysParser extends LyricParser {
  static final _property = RegExp(r'^\[[0-8]\]');
  static final _time = RegExp(r'\((\d+),(\d+)\)');
  static final _rows = RegExp(_property.pattern + r'[^\r\n]*', multiLine: true);

  @override
  bool canParse(String mainLyric) => _rows
      .allMatches(stripLyricBom(mainLyric))
      .any((row) => hasTimedWord(row[0]!, _time));

  @override
  LyricDocument parse(String mainLyric, {String? translationLyric}) =>
      _parseLyricify(mainLyric, translationLyric, _parseLine);

  LyricLine? _parseLine(String line, Map<int, String> translations) {
    final header = _property.matchAsPrefix(line);
    if (header == null) return null;
    final words = <LyricWord>[];
    var offset = header.end;
    for (final match in _time.allMatches(line, offset)) {
      final textStart = offset;
      offset = match.end;
      final start = parseLyricMilliseconds(match[1]!);
      if (start == null) continue;
      final duration = parseLyricMilliseconds(match[2]!, base: start);
      if (duration == null) continue;
      words.add(LyricWord(
        text: line.substring(textStart, match.start),
        start: Duration(milliseconds: start),
        end: Duration(milliseconds: start + duration),
      ));
    }
    final start = inferLineStart(words);
    if (start == null) return null;
    return LyricLine(
      start: start,
      end: inferLineEnd(words),
      text: words.map((word) => word.text).join(),
      words: words,
      translation:
          LrcParser.findTranslation(translations, start.inMilliseconds, 10),
    );
  }
}

/// Lyricify Lines uses absolute start and end times in milliseconds.
///
/// Automatic detection requires the type tag because a QRC line without
/// word timestamps has the same shape. Pass [LylParser] to parse untagged LYL.
class LylParser extends LyricParser {
  @override
  bool canParse(String mainLyric) {
    final source = stripLyricBom(mainLyric);
    return lylDeclaration.hasMatch(source) &&
        millisecondHeader.allMatches(source).any(isLylRange);
  }

  @override
  LyricDocument parse(String mainLyric, {String? translationLyric}) =>
      _parseLyricify(mainLyric, translationLyric, _parseLine);

  LyricLine? _parseLine(String line, Map<int, String> translations) {
    final match = millisecondHeader.matchAsPrefix(line);
    if (match == null) return null;
    final start = parseLyricMilliseconds(match[1]!);
    final end = parseLyricMilliseconds(match[2]!);
    if (start == null || end == null || end <= start) return null;
    return LyricLine(
      start: Duration(milliseconds: start),
      end: Duration(milliseconds: end),
      text: line.substring(match.end),
      translation: LrcParser.findTranslation(translations, start, 10),
    );
  }
}

LyricDocument _parseLyricify(
  String source,
  String? translation,
  LyricLine? Function(String, Map<int, String>) parseLine,
) {
  final tags = <String, String>{};
  final translations = LrcParser.extractTranslationMap(translation);
  final lines = <LyricLine>[];
  for (final line in splitLyricLines(source)) {
    final tag = extractLyricTag(line);
    if (tag != null) {
      tags[tag.tag] = tag.value;
      continue;
    }
    final entry = parseLine(line, translations);
    if (entry != null) lines.add(entry);
  }
  return LyricDocument(lines: lines, tags: tags);
}
