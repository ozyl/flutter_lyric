import 'lrc_parser.dart' show LrcParser;
import 'parser_utils.dart' show extractLyricTag, splitLyricLines;

abstract class LrcToQrcUtil {
  /// [totalDuration]歌词总时长 可选传
  /// [lastDuration]最后一行歌词时长 可选传
  static String convert(
    String lrc, {
    Duration? totalDuration,
    Duration? lastDuration,
  }) {
    assert(
      totalDuration != null || lastDuration != null,
      'totalDuration or lastDuration must be provided',
    );
    final tags = <String>[];
    final entries = <({Duration start, String text})>[];

    for (final raw in splitLyricLines(lrc)) {
      final line = raw.trimLeft();
      if (extractLyricTag(line) != null) {
        tags.add(line);
        continue;
      }

      final parsed = LrcParser.extractLine(line);
      if (parsed == null) continue;
      final text = parsed.text.trim();
      if (text.isEmpty) continue;

      for (final start in parsed.durations) {
        entries.add((start: start, text: text));
      }
    }

    if (entries.isEmpty) return lrc;

    entries.sort((a, b) => a.start.compareTo(b.start));

    final buffer = StringBuffer();
    for (final t in tags) {
      buffer.writeln(t);
    }

    for (var i = 0; i < entries.length; i++) {
      final current = entries[i];
      Duration duration;

      if (i + 1 < entries.length) {
        duration = entries[i + 1].start - current.start;
      } else {
        duration = lastDuration ?? (totalDuration! - current.start);
        if (duration < Duration.zero) {
          duration = Duration.zero;
        }
      }

      buffer.writeln(
        '[${current.start.inMilliseconds},${duration.inMilliseconds}]'
        '${current.text}'
        '(${current.start.inMilliseconds},${duration.inMilliseconds})',
      );
    }

    return buffer.toString().trim();
  }
}
