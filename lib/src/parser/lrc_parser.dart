import '../model/lyric_document.dart' show LyricDocument, LyricLine;

import 'lrc_line.dart';
import 'lyric_parser.dart' show LyricParser;
import 'parser_utils.dart';

// Capture only the milliseconds used by plain LRC. Longer fractions are
// still part of the timestamp, including in external translations.
const _pattern = r'\[(\d+):(\d{2})(?:[.:](\d{1,3})\d*)?\]';
final _stamp = RegExp(_pattern);

// Plain and inline LRC share the same clock, with different capture precision.
Duration? readLrcTime(Match match, {int group = 1}) {
  final minutes = int.tryParse(match[group]!);
  if (minutes == null ||
      minutes > maxLyricMicroseconds ~/ Duration.microsecondsPerMinute) {
    return null;
  }
  final fraction = match[group + 2] ?? '';
  final time = Duration(
    minutes: minutes,
    seconds: int.parse(match[group + 1]!),
    microseconds: int.parse(fraction.padRight(6, '0')),
  );
  return time.inMicroseconds <= maxLyricMicroseconds ? time : null;
}

class LrcParser extends LyricParser {
  @override
  bool canParse(String mainLyric) => splitLyricLines(mainLyric).any((line) {
        final first = _stamp.matchAsPrefix(line.trimLeft());
        return first != null && readLrcTime(first) != null;
      });

  @override
  LyricDocument parse(String mainLyric, {String? translationLyric}) {
    final idTags = <String, String>{};
    final lines = <LyricLine>[];
    // 提取翻译歌词
    var translationMap = extractTranslationMap(translationLyric);
    for (final raw in splitLyricLines(mainLyric)) {
      final line = raw.trimLeft();
      // 提取标签内容
      final tagInfo = extractLyricTag(line);
      if (tagInfo != null) {
        final tag = tagInfo;
        idTags[tag.tag] = tag.value;
        continue;
      }
      final lineInfo = extractLine(line);
      if (lineInfo != null) {
        final lrcLine = lineInfo;
        for (var duration in lrcLine.durations) {
          lines.add(
            LyricLine(
              start: duration,
              text: lrcLine.text,
              translation: translationMap[duration.inMilliseconds],
            ),
          );
        }
      }
    }
    return LyricDocument(lines: lines, tags: idTags);
  }

  static Map<int, String> extractTranslationMap(String? translationLyric) {
    // 提取翻译歌词
    var translationMap = <int, String>{};
    for (final line in splitLyricLines(translationLyric ?? '')) {
      final lineInfo = LrcParser.extractLine(line);
      if (lineInfo != null) {
        final lrcLine = lineInfo;
        if (isTranslationPlaceholder(lrcLine.text)) continue;
        for (var duration in lrcLine.durations) {
          translationMap[duration.inMilliseconds] = lrcLine.text;
        }
      }
    }
    return translationMap;
  }

  static String? findTranslation(
      Map<int, String> translationMap, int ms, int tolerance) {
    var t = translationMap[ms];
    if (t != null) {
      return t;
    }
    for (var i = 1; i <= tolerance; i++) {
      if (translationMap[ms - i] != null) {
        return translationMap[ms - i];
      }
      if (translationMap[ms + i] != null) {
        return translationMap[ms + i];
      }
    }
    return null;
  }

  static LrcLine? extractLine(String line) {
    line = line.trimLeft();
    final durations = <Duration>[];
    final text = StringBuffer();
    var offset = 0;
    for (final match in _stamp.allMatches(line)) {
      if (durations.isEmpty && match.start != 0) return null;
      final time = readLrcTime(match);
      if (time == null) continue;
      // Ignore whitespace between leading repeats, preserving the lyric
      // itself and literal invalid markers in the middle of the text.
      final part = line.substring(offset, match.start);
      if (text.isNotEmpty || part.trim().isNotEmpty) text.write(part);
      durations.add(time);
      offset = match.end;
    }
    if (durations.isEmpty) return null;
    text.write(line.substring(offset));
    return LrcLine(durations: durations, text: text.toString());
  }
}
