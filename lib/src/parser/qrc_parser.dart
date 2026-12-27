import '../model/lyric_document.dart' show LyricDocument, LyricLine, LyricWord;
import '../model/pair.dart';

import 'lrc_parser.dart';
import 'lyric_parser.dart' show LyricParser;
import 'parser_utils.dart';

class QrcParser extends LyricParser {
  static final _xmlComment = RegExp(r'<!--.*?-->', dotAll: true);
  static final _contentAttribute =
      RegExp(r'''\bLyricContent\s*=\s*(["'])(.*?)\1''', dotAll: true);
  static final _entity =
      RegExp(r'&(amp|lt|gt|quot|apos|#(\d+)|#x([\da-fA-F]+));');
  static const _namedEntities = {
    'amp': '&',
    'lt': '<',
    'gt': '>',
    'quot': '"',
    'apos': "'",
  };
  static final _lineTime = RegExp(r'\[\d+,\d+\]');
  static final _timedLine = RegExp(
    r'^\[\d+,\d+\](?![ \t]*[<(]\d+,\d+,\d+[>)])[^\r\n]*\(\d+,\d+\)',
    multiLine: true,
  );
  static final _wordTime = RegExp(r'\(\d+,\d+\)');
  static final _timeParts = RegExp(r'.(\d+),(\d+).');

  static String _lyricContent(String source) {
    if (!source.trimLeft().startsWith('<')) return source;
    // Ignore disabled tracks before decoding any literal lyric entities.
    source = source.replaceAll(_xmlComment, '');
    // Tracks can start with an empty slot. Never merge a later translation
    // track into the first timed one. Keep metadata for explicit parsing.
    String? first;
    for (final attribute in _contentAttribute.allMatches(source)) {
      final content = _decodeContent(attribute[2]!);
      if (_timedLine.hasMatch(stripLyricBom(content))) return content;
      first ??= content;
    }
    return first ?? source;
  }

  static String _decodeContent(String content) {
    // Decode only the attribute, once, before detection and line splitting.
    // Raw QRC and escaped literal references such as &amp;#10; stay literal.
    return content.replaceAllMapped(_entity, (match) {
      final named = _namedEntities[match[1]];
      if (named != null) return named;
      final hex = match[3];
      final code =
          hex == null ? int.tryParse(match[2]!) : int.tryParse(hex, radix: 16);
      if (code == null ||
          (code < 0x20 && code != 9 && code != 10 && code != 13) ||
          (code >= 0xD800 && code <= 0xDFFF) ||
          code == 0xFFFE ||
          code == 0xFFFF ||
          code > 0x10FFFF) {
        return match[0]!;
      }
      return String.fromCharCode(code);
    });
  }

  @override
  bool canParse(String mainLyric) {
    final content = stripLyricBom(_lyricContent(mainLyric));
    return _timedLine.hasMatch(content);
  }

  @override
  LyricDocument parse(String mainLyric, {String? translationLyric}) {
    final idTags = <String, String>{};
    final translationMap = LrcParser.extractTranslationMap(translationLyric);
    final lines = <LyricLine>[];
    for (final line in splitLyricLines(_lyricContent(mainLyric))) {
      final tag = extractLyricTag(line);
      if (tag != null) {
        idTags[tag.tag] = tag.value;
        continue;
      }
      var startTime = Duration.zero;
      var endTime = Duration.zero;
      final text = StringBuffer();
      final words = <LyricWord>[];
      // Scan timestamps directly so an untimed suffix is only searched once.
      var offset = 0;
      for (final match in _wordTime.allMatches(line)) {
        final header = _lineTime.matchAsPrefix(line, offset);
        if (header != null) {
          final time = extractTime(header.group(0)!);
          startTime = time.first;
          endTime = time.first + time.second;
          offset = header.end;
        }
        final wordText = line.substring(offset, match.start);
        offset = match.end;
        text.write(wordText);
        final time = extractTime(match.group(0)!);
        words.add(LyricWord(
            text: wordText, start: time.first, end: time.first + time.second));
      }
      if (words.isEmpty) continue;
      lines.add(LyricLine(
        start: startTime,
        end: endTime,
        text: text.toString(),
        words: words,
        translation: LrcParser.findTranslation(
            translationMap, startTime.inMilliseconds, 10),
      ));
    }
    return LyricDocument(lines: lines, tags: idTags);
  }

  Pair<Duration, Duration> extractTime(String time) {
    final timeMatch = _timeParts.firstMatch(time);
    final start = timeMatch!.group(1)!;
    final duration = timeMatch.group(2)!;
    return Pair(
        first: Duration(milliseconds: int.parse(start)),
        second: Duration(milliseconds: int.parse(duration)));
  }
}
