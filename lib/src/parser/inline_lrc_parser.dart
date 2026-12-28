import 'dart:collection';

import '../model/lyric_document.dart' show LyricDocument, LyricLine, LyricWord;
import 'lrc_parser.dart';
import 'lyric_parser.dart' show LyricParser;
import 'lyricify_parser.dart' show LysParser;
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

const _clock = r'(\d+):(\d{1,2})(?:[.:](\d{1,6})\d*)?';
final _stamp = RegExp(r'\[' + _clock + r'\]|<' + _clock + r'>');
final _awlrc = RegExp(r'^\[awlrc:([^\[\]]+)\]\s*$', caseSensitive: false);
final _awlrcField = RegExp(r'^([^,:\s]+):[a-zA-Z0-9+/]+={0,2}$');
const _lyricFields = {'lrc', 'awlrc', 'tlrc', 'rlrc'};

// Only LX Music containers are invisible to SPL translation detection.
// Validate the field syntax without decoding the embedded lyrics.
bool _isAwlrcContainer(String line) {
  final match = _awlrc.firstMatch(line);
  if (match == null) return false;
  var hasLyrics = false;
  for (final field in match[1]!.split(',')) {
    final part = _awlrcField.firstMatch(field);
    if (part == null) return false;
    if (_lyricFields.contains(part[1]!.toLowerCase())) hasLyrics = true;
  }
  return hasLyrics;
}

class _Stamp {
  final int start;
  final int end;
  final bool square;
  final bool singleDigitSeconds;
  final Duration time;

  _Stamp(RegExpMatch match, this.time)
      : start = match.start,
        end = match.end,
        square = match[1] != null,
        singleDigitSeconds = (match[2] ?? match[5]!).length == 1;

  Duration? shiftedBy(Duration shift) {
    final shifted = time + shift;
    return shifted.inMicroseconds <= maxLyricMicroseconds ? shifted : null;
  }
}

// Reject invalid line starts. Invalid markers inside a lyric remain text.
List<_Stamp> _readStamps(String line) {
  if (!line.startsWith('[')) return const [];
  final result = <_Stamp>[];
  for (final match in _stamp.allMatches(line)) {
    if (result.isEmpty && match.start != 0) break;
    final time = readLrcTime(match, group: match[1] == null ? 4 : 1);
    if (time != null) result.add(_Stamp(match, time));
  }
  return result;
}

bool _isTranslation(String line) =>
    line.isNotEmpty &&
    !line.startsWith('#') &&
    !line.startsWith('//') &&
    // Brackets can be literal text. Leading timestamps that failed to
    // parse and metadata still break translation adjacency.
    (!line.startsWith('[') ||
        (_stamp.matchAsPrefix(line) == null &&
            extractLyricTag(line) == null &&
            millisecondHeader.matchAsPrefix(line) == null &&
            !LysParser().canParse(line)));

bool _hasTextBetween(String line, int start, int end) =>
    end > start && line.substring(start, end).trim().isNotEmpty;

/// Leading square stamps separated only by whitespace repeat a chorus.
/// Only stamps following text delimit syllables.
int _leadingStampCount(String line, List<_Stamp> stamps) {
  var count = 1;
  while (count < stamps.length &&
      stamps[count].square &&
      !_hasTextBetween(line, stamps[count - 1].end, stamps[count].start)) {
    count++;
  }
  return count;
}

LyricParser? detectInlineLrc(String source) {
  final detector = LrcDetection();
  for (final line in splitLyricLines(source)) {
    detector.add(line);
    if (detector._spl) break;
  }
  return detector.inlineParser;
}

// The default detector counts all LRC dialects together. Standalone dialect
// checks can stop as soon as the file is unambiguously SPL.
class LrcDetection {
  int count = 0;
  bool _angle = false;
  bool _square = false;
  bool _followsText = false;
  bool _sawTranslation = false;
  bool _confirmedTranslation = false;
  bool _repeatedStart = false;
  bool _spl = false;
  final _starts = <Duration>{};

  LyricParser? get inlineParser {
    if (_spl || (_confirmedTranslation && !_repeatedStart)) return SplParser();
    if (_angle) return EnhancedLrcParser();
    if (_square) return EslrcParser();
    return null;
  }

  void _selectSpl() {
    _spl = true;
    _starts.clear();
  }

  void endTranslation() => _followsText = false;

  void add(String raw) {
    final line = raw.trimLeft();
    final stamps = _readStamps(line);
    if (stamps.isEmpty) {
      if (_followsText && _isAwlrcContainer(line)) return;
      if (_followsText && _isTranslation(line)) {
        // A second lyric with its own translation resolves the ambiguity,
        // even when it is the last lyric in the file.
        if (_confirmedTranslation) return _selectSpl();
        _sawTranslation = true;
      }
      _followsText = false;
      return;
    }
    count++;
    if (_spl) return;
    var offset = 0;
    var hasText = false;
    // A "//" placeholder may be split by valid inline stamps.
    final text =
        stamps.length > 1 && line.contains('/') ? StringBuffer() : null;
    for (final match in stamps) {
      if (match.singleDigitSeconds) return _selectSpl();
      text?.write(line.substring(offset, match.start));
      if (_hasTextBetween(line, offset, match.start)) {
        hasText = true;
      }
      if (!match.square) {
        _angle = true;
      } else if (hasText) {
        _square = true;
      }
      offset = match.end;
    }
    if (_angle && _square) return _selectSpl();
    // Only real lyrics can precede or confirm an untimed translation.
    if (text != null) {
      text.write(line.substring(offset));
      _followsText = !isTranslationPlaceholder(text.toString());
    } else {
      _followsText =
          hasText || !isTranslationPlaceholder(line.substring(offset));
    }
    if (!_followsText) return;
    if (_sawTranslation) _confirmedTranslation = true;
    // A lone note cannot justify merging simultaneous vocals elsewhere in
    // the file. Only count lyric starts, never word times or closing stamps.
    if (!_repeatedStart) {
      final count = _leadingStampCount(line, stamps);
      for (var i = 0; i < count; i++) {
        if (!_starts.add(stamps[i].time)) {
          _repeatedStart = true;
          _starts.clear();
          break;
        }
      }
    }
  }
}

abstract class _InlineLrcParser extends LyricParser {
  @override
  LyricDocument parse(String mainLyric, {String? translationLyric}) {
    final spl = this is SplParser;
    final tags = <String, String>{};
    final entries = <_Entry>[];
    final byStart = SplayTreeMap<Duration, _Entry>();
    final preceding = <_Entry>[];
    final previousMainRow = <_Entry>{};
    var canEndPreviousMainRow = false;
    for (final raw in splitLyricLines(mainLyric)) {
      final line = raw.trimLeft();
      if (spl && _isAwlrcContainer(line)) continue;
      final tag = extractLyricTag(line);
      if (tag != null) {
        tags[tag.tag] = tag.value;
        preceding.clear();
        continue;
      }
      final stamps = _readStamps(line);
      if (stamps.isEmpty) {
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
      final count = _leadingStampCount(line, stamps);
      final first = stamps.first.time;
      final rowStart = entries.length;
      var timedTranslation = false;
      for (final stamp in stamps.take(count)) {
        final start = stamp.time;
        // SPL repeats the original absolute timestamps. Other dialects
        // repeat the first occurrence's relative word offsets.
        final shift = spl ? Duration.zero : start - first;
        final entry = _Entry.read(line, start, stamps, count, shift);
        if (spl) {
          // A separate end belongs to the preceding lyric in file order.
          // It must not become a global cutoff for overlapping voices.
          if (entry.isBlank) {
            if (!canEndPreviousMainRow) continue;
            for (final previous in previousMainRow) {
              if (start > previous.start) previous.separateEnd ??= start;
            }
            continue;
          }
          final main = byStart[start];
          final placeholder = isTranslationPlaceholder(entry.text);
          if (main != null) {
            if (!placeholder) {
              main.translations.add(entry.text);
              timedTranslation = true;
            }
            preceding.add(main);
            continue;
          }
          // A "//" placeholder before its lyric must not claim the start
          // or shorten the previous line.
          if (placeholder) continue;
          preceding.add(entry);
        }
        byStart[start] = entry;
        entries.add(entry);
      }
      if (spl && entries.length > rowStart) {
        previousMainRow
          ..clear()
          ..addAll(entries.getRange(rowStart, entries.length));
        canEndPreviousMainRow = true;
      } else if (timedTranslation) {
        // A translation for an older row can carry its own end marker.
        // Like an inline end on that translation, it must leave vocals alone.
        canEndPreviousMainRow = preceding.any(previousMainRow.contains);
      }
    }

    final external = LrcParser.extractTranslationMap(translationLyric);
    final lines = <LyricLine>[];
    for (final entry in entries) {
      final infer = entry.end == null &&
          (spl || (entry.markers != null && !entry.isBlank));
      lines.add(entry.toLine(
        infer ? entry.separateEnd ?? byStart.firstKeyAfter(entry.start) : null,
        external[entry.start.inMilliseconds],
        spl,
      ));
    }
    return LyricDocument(lines: lines, tags: tags);
  }
}

class _WordMarker {
  final int offset;
  final Duration time;

  _WordMarker(this.offset, this.time);
}

class _Entry {
  final Duration start;
  final Duration? end;
  Duration? separateEnd;
  final String text;
  final List<_WordMarker>? markers;
  final translations = <String>[];

  _Entry(this.start, this.end, this.text, this.markers);

  bool get isBlank => text.trim().isEmpty;

  LyricLine toLine(Duration? next, String? external, bool spl) {
    // A standalone SPL timestamp or the next lyric can close this line.
    // Split only after resolving that boundary so ignored markers leave
    // the surrounding text, including whitespace, in the same word.
    final words = <LyricWord>[];
    final boundaries = markers;
    // A lone SPL end stamp is line timing, even if a repeat starts after it.
    final lineOnly = spl &&
        boundaries != null &&
        boundaries.length == 1 &&
        text.substring(boundaries.single.offset).trim().isEmpty;
    if (boundaries != null && !lineOnly) {
      var offset = 0;
      var wordStart = start;
      void finishWord(int until, Duration? time) {
        final value = text.substring(offset, until);
        if (value.trim().isNotEmpty) {
          words.add(LyricWord(text: value, start: wordStart, end: time));
        }
        offset = until;
      }

      final limit = end ?? (spl ? next : null);
      for (final marker in boundaries) {
        final time = marker.time;
        if (time <= wordStart || (limit != null && time > limit)) continue;
        // A word cannot start at the closing timestamp itself.
        if (time == limit && (end == null || marker != boundaries.last)) {
          continue;
        }
        finishWord(marker.offset, time);
        wordStart = time;
      }
      finishWord(text.length, null);
    }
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

  static _Entry read(String line, Duration start, List<_Stamp> stamps,
      int count, Duration shift) {
    var offset = stamps[count - 1].end;
    if (count == stamps.length) {
      return _Entry(start, null, line.substring(offset), null);
    }
    // A final stamp closes the last word, even with trailing padding.
    final tail = line.substring(stamps.last.end);
    final lastTime = stamps.last.shiftedBy(shift);
    final end = lastTime != null && lastTime > start && tail.trim().isEmpty
        ? lastTime
        : null;
    final markers = <_WordMarker>[];
    final text = StringBuffer();
    for (final stamp in stamps.skip(count)) {
      text.write(line.substring(offset, stamp.start));
      offset = stamp.end;
      final time = stamp.shiftedBy(shift);
      if (time != null) markers.add(_WordMarker(text.length, time));
    }
    text.write(tail);
    return _Entry(start, end, text.toString(), markers);
  }
}
