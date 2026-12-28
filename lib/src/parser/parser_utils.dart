import 'dart:convert';

import '../model/lyric_document.dart' show LyricTag, LyricWord, lyricWordEnd;

String stripLyricBom(String source) =>
    source.startsWith('\uFEFF') ? source.substring(1) : source;

final _xmlComment = RegExp(r'<!--.*?-->\s*', dotAll: true);
final _xmlInstruction = RegExp(r'<\?.*?\?>\s*', dotAll: true);

// A document type can contain whole sample tracks inside quoted entity
// declarations. Skip the declaration without expanding any entities.
final _doctype = RegExp(
  r'''<!DOCTYPE\s+(?:[^"'\[>]|"[^"]*"|'[^']*')*'''
  r'''(?:\[(?:<!--.*?-->|<\?.*?\?>|[^\]"']|"[^"]*"|'[^']*')*\]\s*)?>\s*''',
  dotAll: true,
);

String skipLyricXmlProlog(String source) {
  final xml = source.trimLeft();
  if (!xml.startsWith('<')) return source;
  var offset = 0;
  while (true) {
    final declaration = _xmlInstruction.matchAsPrefix(xml, offset) ??
        _xmlComment.matchAsPrefix(xml, offset) ??
        _doctype.matchAsPrefix(xml, offset);
    if (declaration == null) return xml.substring(offset);
    offset = declaration.end;
  }
}

// Preserve spacing in real translations, even when ignoring padded markers.
bool isTranslationPlaceholder(String text) {
  final trimmed = text.trim();
  return trimmed.isEmpty || trimmed == '//';
}

// Keep the words in text order even when a later syllable starts first.
Duration? inferLineStart(List<LyricWord> words) {
  Duration? earliest;
  for (final word in words) {
    if (earliest == null || word.start < earliest) earliest = word.start;
  }
  return earliest;
}

// Leave the line open if any word still needs the next line's start. The
// countdown timeline also accounts for explicit ends beyond that boundary.
Duration? inferLineEnd(List<LyricWord> words) {
  Duration? latest;
  for (var i = 0; i < words.length; i++) {
    final next = i + 1 < words.length ? words[i + 1].start : null;
    final end = lyricWordEnd(words[i], next);
    if (end == null) return null;
    if (latest == null || end > latest) latest = end;
  }
  return latest;
}

// Preserve spaces in lyric text and timed words while removing CR/LF endings.
Iterable<String> splitLyricLines(String source) =>
    LineSplitter.split(stripLyricBom(source));

/// 解析标签，不是标签返回 null。
LyricTag? extractLyricTag(String line) {
  final match = RegExp(r'^\[(\D*?):(.*?)\]').firstMatch(line);
  if (match == null) return null;
  return LyricTag(tag: match.group(1)!, value: match.group(2)!);
}

// Duration uses microseconds. Keep the sum exact on the web and prevent
// native integer overflow when converting large millisecond timestamps.
const maxLyricMicroseconds = 9007199254740991;
const maxLyricMilliseconds =
    maxLyricMicroseconds ~/ Duration.microsecondsPerMillisecond;

int? parseLyricMilliseconds(String value, {int base = 0}) {
  final ms = int.tryParse(value);
  if (ms == null || ms < 0 || ms > maxLyricMilliseconds - base) return null;
  return ms;
}

// Detection must accept the same start/duration pairs as parsing. Check
// beyond the first marker because a later word can still be usable.
int? _validStart(Match time, {int base = 0}) {
  final start = parseLyricMilliseconds(time[1]!, base: base);
  if (start == null ||
      parseLyricMilliseconds(time[2]!, base: base + start) == null) {
    return null;
  }
  return base + start;
}

bool hasTimedWord(String line, RegExp words, {int base = 0}) =>
    words.allMatches(line).any((word) => _validStart(word, base: base) != null);

// The three word-timed millisecond formats share a header. Classify each
// row once, using the same checks for auto-detection and canParse.
final millisecondHeader = RegExp(r'^\[(\d+),(\d+)\]', multiLine: true);
final qrcPair = RegExp(r'\((\d+),(\d+)\)');
final yrcSyllable = RegExp(r'\((\d+),(\d+),\d+\)');
final krcSyllable = RegExp(r'<(\d+),(\d+),\d+>');
final _leadingKrcSyllable = RegExp(r'[ \t]*' + krcSyllable.pattern);

enum TimedFormat { krc, yrc, qrc }

// Skip directly between possible markers rather than retrying the pair
// pattern on every character in a line of YRC triples.
Match? _firstPair(String line, int offset) {
  while (offset >= 0) {
    final match = qrcPair.matchAsPrefix(line, offset);
    if (match != null) return match;
    offset = line.indexOf('(', offset + 1);
  }
  return null;
}

TimedFormat? timedFormat(String line, [Match? header]) {
  header ??= millisecondHeader.matchAsPrefix(line);
  if (header == null) return null;
  final start = _validStart(header);
  if (start == null) return null;
  final krc = _leadingKrcSyllable.matchAsPrefix(line, header.end);
  final first = line.indexOf('(', header.end);
  if (first < 0 && krc == null) return null;
  final end = start + int.parse(header[2]!);
  final pair = _firstPair(line, first);
  // A valid first QRC pair in the line's time range already wins over
  // any later singer label. Avoid scanning every word for a YRC triple.
  if (krc == null && pair != null && pair.start == first) {
    final time = _validStart(pair);
    if (time != null && time >= start && time <= end) return TimedFormat.qrc;
  }
  final triple = krc == null ? yrcSyllable.firstMatch(line) : null;
  if (krc == null && triple == null) {
    return pair != null &&
            (_validStart(pair) != null || hasTimedWord(line, qrcPair))
        ? TimedFormat.qrc
        : null;
  }

  if (pair != null) {
    if (triple != null &&
        line.substring(header.end, triple.start).trim().isNotEmpty) {
      // A singer label and QRC text can both precede a triple. Prefer
      // the markers whose absolute times fall within the line.
      bool inLine(RegExpMatch marker) {
        final time = _validStart(marker);
        return time != null && time >= start && time <= end;
      }

      if (qrcPair.allMatches(line).any(inLine)) return TimedFormat.qrc;
      if (yrcSyllable.allMatches(line).any(inLine)) return TimedFormat.yrc;
      return hasTimedWord(line, qrcPair) ? TimedFormat.qrc : null;
    }
    if (_hasAlignedQrcWords(line, start, end, krc)) return TimedFormat.qrc;
  }

  if (krc != null) {
    return _validStart(krc, base: start) != null ||
            hasTimedWord(line, krcSyllable, base: start)
        ? TimedFormat.krc
        : null;
  }
  return _validStart(triple!) != null || hasTimedWord(line, yrcSyllable)
      ? TimedFormat.yrc
      : null;
}

// A QRC row can start with literal text resembling a KRC or YRC triple.
// A lone (1,2) inside a genuine first syllable is weak evidence for QRC.
bool _hasAlignedQrcWords(String line, int start, int end, Match? syllable) {
  var found = false;
  int? trailingStart;
  for (final pair in qrcPair.allMatches(line)) {
    final time = parseLyricMilliseconds(pair[1]!);
    if (time == null || time < start || time > end) continue;
    final length = parseLyricMilliseconds(pair[2]!, base: time);
    if (length == null) continue;
    if (found || time == start || time + length == end) return true;
    found = true;
    if (time + length < end && line.substring(pair.end).trim().isEmpty) {
      trailingStart = time;
    }
  }
  if (trailingStart == null) return false;

  // A single delayed QRC word can fit entirely inside the line. Its suffix
  // is stronger evidence if the only leading KRC-like syllable ends earlier.
  if (syllable == null || line.indexOf(krcSyllable, syllable.end) != -1) {
    return false;
  }
  final offset = parseLyricMilliseconds(syllable[1]!, base: start);
  if (offset == null) return true;
  final syllableStart = start + offset;
  final length = parseLyricMilliseconds(syllable[2]!, base: syllableStart);
  return length == null || syllableStart + length < trailingStart;
}
