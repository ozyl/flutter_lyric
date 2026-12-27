import 'dart:collection';

import '../model/lyric_document.dart' show LyricDocument, LyricLine, LyricWord;
import 'lrc_parser.dart';
import 'lyric_parser.dart' show LyricParser;
import 'parser_utils.dart';

/// Enhanced LRC (A2) uses angle brackets for word start times.
class EnhancedLrcParser extends _InlineLrcParser {
  @override
  bool canParse(String mainLyric) =>
      detectInlineLrc(mainLyric) is EnhancedLrcParser;
}

/// ESLyric uses square brackets between words and at the end of a line.
class EslrcParser extends _InlineLrcParser {
  @override
  bool canParse(String mainLyric) => detectInlineLrc(mainLyric) is EslrcParser;
}

/// Salt Player Lyrics. Select explicitly to merge same-time translations in
/// files that would otherwise be indistinguishable from ordinary LRC.
class SplParser extends _InlineLrcParser {
  @override
  bool canParse(String mainLyric) => detectInlineLrc(mainLyric) is SplParser;
}

const _clock = r'(\d{1,3}):(\d{1,2})(?:[.:](\d{1,6}))?';
final _stamp = RegExp(r'\[' + _clock + r'\]|<' + _clock + r'>');
final _awlrc = RegExp(r'^\[awlrc:.*\]\s*$', caseSensitive: false);

bool _isTranslation(String line) =>
    line.isNotEmpty &&
    !line.startsWith('[') &&
    !line.startsWith('#') &&
    !line.startsWith('//');

bool _hasTextBetween(String line, int start, int end) =>
    end > start && line.substring(start, end).trim().isNotEmpty;

/// Leading square stamps separated only by whitespace repeat a chorus.
/// Only stamps following text delimit syllables.
LyricParser? detectInlineLrc(String source) {
  var angle = false;
  var square = false;
  var followsText = false;
  var pendingTranslation = false;
  for (final raw in splitLyricLines(source)) {
    final line = raw.trimLeft();
    if (!line.startsWith('[') || _stamp.matchAsPrefix(line) == null) {
      if (followsText && _awlrc.hasMatch(line)) continue;
      if (followsText && _isTranslation(line)) pendingTranslation = true;
      followsText = false;
      continue;
    }
    var offset = 0;
    var hasText = false;
    for (final match in _stamp.allMatches(line)) {
      if ((match[2] ?? match[5]!).length == 1) return SplParser();
      if (_hasTextBetween(line, offset, match.start)) {
        hasText = true;
      }
      if (match[1] == null) {
        angle = true;
      } else if (hasText) {
        square = true;
      }
      offset = match.end;
    }
    if (angle && square) return SplParser();
    followsText = hasText || line.substring(offset).trim().isNotEmpty;
    // Untimed text after the last lyric may just be a footer. Wait for
    // another lyric before merging duplicate timestamps throughout the file.
    if (pendingTranslation && followsText) return SplParser();
  }
  if (angle) return EnhancedLrcParser();
  if (square) return EslrcParser();
  return null;
}

Duration _time(RegExpMatch match) {
  final fraction = (match[3] ?? match[6] ?? '').padRight(6, '0');
  return Duration(
    minutes: int.parse(match[1] ?? match[4]!),
    seconds: int.parse(match[2] ?? match[5]!),
    microseconds: int.parse(fraction),
  );
}

abstract class _InlineLrcParser extends LyricParser {
  @override
  LyricDocument parse(String mainLyric, {String? translationLyric}) {
    final spl = this is SplParser;
    final tags = <String, String>{};
    final entries = <_Entry>[];
    final byStart = SplayTreeMap<Duration, _Entry>();
    final preceding = <_Entry>[];
    for (final raw in splitLyricLines(mainLyric)) {
      final line = raw.trimLeft();
      if (spl && _awlrc.hasMatch(line)) continue;
      final tag = extractLyricTag(line);
      if (tag != null) {
        tags[tag.tag] = tag.value;
        preceding.clear();
        continue;
      }
      if (!line.startsWith('[') || _stamp.matchAsPrefix(line) == null) {
        if (spl && _isTranslation(line)) {
          for (final entry in preceding) {
            entry.translations.add(raw);
          }
        } else {
          preceding.clear();
        }
        continue;
      }

      preceding.clear();
      final stamps = _stamp.allMatches(line).toList();
      var count = 1;
      while (count < stamps.length &&
          stamps[count][1] != null &&
          !_hasTextBetween(line, stamps[count - 1].end, stamps[count].start)) {
        count++;
      }
      final first = _time(stamps.first);
      for (final stamp in stamps.take(count)) {
        final start = _time(stamp);
        final entry = _Entry.read(line, start, stamps, count, start - first);
        if (spl) {
          // An empty timestamp closes the preceding line, even when it
          // coincides with the next lyric. Never use it as a translation.
          if (entry.isBlank) {
            byStart.putIfAbsent(start, () => entry);
            continue;
          }
          final main = byStart[start];
          if (main != null && !main.isBlank) {
            main.translations.add(entry.text);
            preceding.add(main);
            continue;
          }
          preceding.add(entry);
        }
        byStart[start] = entry;
        entries.add(entry);
      }
    }

    final external = LrcParser.extractTranslationMap(translationLyric);
    final lines = <LyricLine>[];
    for (final entry in entries) {
      final infer = entry.end == null && (spl || entry.words.isNotEmpty);
      lines.add(entry.toLine(
        infer ? byStart.firstKeyAfter(entry.start) : null,
        external[entry.start.inMilliseconds],
      ));
    }
    return LyricDocument(lines: lines, tags: tags);
  }
}

class _Entry {
  final Duration start;
  final Duration? end;
  final String text;
  final List<LyricWord> words;
  final translations = <String>[];

  _Entry(this.start, this.end, this.text, this.words);

  bool get isBlank => text.trim().isEmpty;

  LyricLine toLine(Duration? next, String? external) {
    if (next != null && words.isNotEmpty) {
      final last = words.last;
      if (next > last.start) {
        words.last = LyricWord(text: last.text, start: last.start, end: next);
      } else {
        next = null;
      }
    }
    return LyricLine(
      start: start,
      end: end ?? next,
      text: text,
      words: words.isEmpty ? null : words,
      translation:
          external ?? (translations.isEmpty ? null : translations.join('\n')),
    );
  }

  static _Entry read(String line, Duration start, List<RegExpMatch> stamps,
      int count, Duration shift) {
    var offset = stamps[count - 1].end;
    if (count == stamps.length) {
      return _Entry(start, null, line.substring(offset), []);
    }
    // A final stamp closes the last word. Drop out-of-order boundaries
    // without dropping the lyric text on either side of them.
    final tail = line.substring(stamps.last.end);
    final lastTime = _time(stamps.last) + shift;
    final end = tail.trim().isEmpty && lastTime > start ? lastTime : null;
    final words = <LyricWord>[];
    final text = StringBuffer();
    final part = StringBuffer();
    var wordStart = start;
    void finishWord(Duration? end) {
      if (part.isEmpty) return;
      final value = part.toString();
      if (value.trim().isNotEmpty) {
        words.add(LyricWord(text: value, start: wordStart, end: end));
      }
      text.write(value);
      part.clear();
    }

    for (final stamp in stamps.skip(count)) {
      part.write(line.substring(offset, stamp.start));
      offset = stamp.end;
      // Repeated choruses share the first occurrence's word offsets.
      final time = _time(stamp) + shift;
      if (time <= wordStart || (end != null && time > end)) continue;
      finishWord(time);
      wordStart = time;
    }
    part.write(tail);
    finishWord(null);
    return _Entry(start, end, text.toString(), words);
  }
}
