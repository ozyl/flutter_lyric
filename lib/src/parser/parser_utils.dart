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

// A QRC row can start with literal text resembling a KRC or YRC triple.
// A lone (1,2) inside a genuine first syllable is weak evidence for QRC.
final _lineClock = RegExp(r'^\[(\d+),(\d+)\]');
final _qrcPair = RegExp(r'\((\d+),(\d+)\)');
final krcSyllable = RegExp(r'<(\d+),(\d+),\d+>');
final _leadingKrcSyllable = RegExp(r'[ \t]*' + krcSyllable.pattern);

bool hasAlignedQrcWords(String line) {
  if (!line.contains('(')) return false;
  final header = _lineClock.matchAsPrefix(line);
  if (header == null) return false;
  final start = parseLyricMilliseconds(header[1]!);
  if (start == null) return false;
  final duration = parseLyricMilliseconds(header[2]!, base: start);
  if (duration == null) return false;
  final end = start + duration;
  var found = false;
  int? trailingStart;
  for (final pair in _qrcPair.allMatches(line, header.end)) {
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
  final syllable = _leadingKrcSyllable.matchAsPrefix(line, header.end);
  if (syllable == null || line.indexOf(krcSyllable, syllable.end) != -1) {
    return false;
  }
  final offset = parseLyricMilliseconds(syllable[1]!, base: start);
  if (offset == null) return true;
  final syllableStart = start + offset;
  final length = parseLyricMilliseconds(syllable[2]!, base: syllableStart);
  return length == null || syllableStart + length < trailingStart;
}

// KRC and YRC use the same line header but different word clocks.
bool hasTimedLine(String source, RegExp rows, RegExp words,
    {required bool relativeWords}) {
  for (final row in rows.allMatches(stripLyricBom(source))) {
    final start = _validStart(row);
    if (start != null &&
        !hasAlignedQrcWords(row[0]!) &&
        hasTimedWord(row[0]!, words, base: relativeWords ? start : 0)) {
      return true;
    }
  }
  return false;
}

// QRC selection and YRC detection must agree on rows containing both
// a singer label and literal parenthesized numbers.
final _yrcTimedLine = RegExp(
  r'^\[(\d+),(\d+)\](?![ \t]*<\d+,\d+,\d+>)([^\r\n]*?)'
  r'\(\d+,\d+,\d+\)[^\r\n]*',
  multiLine: true,
);
final yrcSyllable = RegExp(r'\((\d+),(\d+),\d+\)');

bool hasYrcTimedLine(String mainLyric) {
  for (final row in _yrcTimedLine.allMatches(stripLyricBom(mainLyric))) {
    final start = parseLyricMilliseconds(row[1]!);
    if (start == null) continue;
    final duration = parseLyricMilliseconds(row[2]!, base: start);
    if (duration == null) continue;
    final line = row[0]!;
    final prefix = row[3]!.trim();
    if (!_qrcPair.hasMatch(line)) {
      if (hasTimedWord(line, yrcSyllable)) return true;
      continue;
    }
    if (prefix.isEmpty) {
      if (!hasAlignedQrcWords(line) && hasTimedWord(line, yrcSyllable)) {
        return true;
      }
      continue;
    }
    // A singer label can be free text. Use the line clock to distinguish
    // literal pairs from QRC timing, regardless of the label's spelling.
    bool inLine(RegExpMatch marker) {
      final time = _validStart(marker);
      return time != null && time >= start && time <= start + duration;
    }

    if (yrcSyllable.allMatches(line).any(inLine) &&
        !_qrcPair.allMatches(line).any(inLine)) {
      return true;
    }
  }
  return false;
}
