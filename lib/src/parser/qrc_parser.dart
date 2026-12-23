import '../model/lyric_document.dart' show LyricDocument, LyricLine, LyricWord;
import '../model/pair.dart';

import 'lrc_parser.dart';
import 'lyric_parser.dart' show LyricParser;
import 'parser_utils.dart';
import 'yrc_parser.dart';

class QrcParser extends LyricParser {
  static final _contentAttribute =
      RegExp(r'''\bLyricContent\s*=\s*(["'])(.*?)\1''', dotAll: true);
  static final _lineTime = RegExp(r'\[\d+,\d+\]');
  static final _wordTime = RegExp(r'\(\d+,\d+\)');
  static final _timeParts = RegExp(r'.(\d+),(\d+).');

  static String _lyricContent(String source) {
    if (!source.trimLeft().startsWith('<')) return source;
    return _contentAttribute.firstMatch(source)?.group(2) ?? source;
  }

  @override
  bool canParse(String mainLyric) {
    final content = stripLyricBom(_lyricContent(mainLyric));
    if (YrcParser().canParse(content)) return false;
    return RegExp(
      r'^\[\d{1,},(\d{1,})?\]',
      multiLine: true,
    ).hasMatch(content);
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
