import '../model/lyric_document.dart' show LyricDocument, LyricLine, LyricWord;
import '../model/pair.dart';

import 'lrc_parser.dart';
import 'lyric_parser.dart' show LyricParser;
import 'parser_utils.dart';

// Consume whole comments, CDATA, instructions and quoted attributes so
// markup inside them cannot be mistaken for a track or a closing tag.
final _xmlTag = RegExp(
  r'''<!--.*?-->|<!\[CDATA\[.*?\]\]>|<\?.*?\?>|</[^\s<>/]+\s*>'''
  r'''|(<(?=[^\s!?/<>])(?:[^<>"']|"[^"]*"|'[^']*')*>)''',
  dotAll: true,
);
final _quotedValue =
    RegExp(r'''(?:\s(LyricContent)\s*=\s*)?(?:"([^"]*)"|'([^']*)')''');
final _qrcRoot = RegExp(r'^<(?:QrcInfos|Lyric(?:_\d+)?)(?=[\s/>])');
final _qrcTrack = RegExp(r'^<Lyric(?:_\d+)?(?=[\s/>])');
final _sectionLabel = RegExp(r'^<([^<>/!?=\r\n]+)>[ \t]*[\r\n]');
final _openingTagName = RegExp(r'''^<([^\s<>/!?="']+)''');
final _closingTag = RegExp(r'^</([^\s<>/]+)\s*>$');
final _lineBreak = RegExp(r'[\r\n]');

Iterable<String> _contentAttributes(String source) sync* {
  for (final tag in _xmlTag.allMatches(source)) {
    final element = tag[1];
    if (element == null || !_qrcTrack.hasMatch(element)) continue;
    for (final value in _quotedValue.allMatches(element)) {
      if (value[1] != null) yield value[2] ?? value[3]!;
    }
  }
}

// Even a container without a usable track must not expose another
// attribute's multiline text to the plain-text parsers.
bool hasQrcXmlTracks(String source) {
  final xml = source.trimLeft();
  return xml.startsWith('<') &&
      (_qrcRoot.hasMatch(xml) || _contentAttributes(xml).isNotEmpty);
}

class QrcParser extends LyricParser {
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
  static final _header = RegExp(r'^\[\d+,\d+\](?![ \t]*[<(]\d+,\d+,\d+[>)])');
  static final _wordTime = RegExp(r'\(\d+,\d+\)');
  static final _timeParts = RegExp(r'.(\d+),(\d+).');

  static bool _isQrcRow(String line) =>
      (_header.hasMatch(line) && !hasYrcTimedLine(line)) ||
      hasAlignedQrcWords(line);

  static bool _hasTimedWord(String content) {
    // Validate the same header and word pairs as parse, stopping at the
    // first usable word. An empty word can still have a valid time.
    for (final line in splitLyricLines(content)) {
      if (!_isQrcRow(line)) continue;
      var offset = 0;
      for (final word in _wordTime.allMatches(line)) {
        final header = _lineTime.matchAsPrefix(line, offset);
        if (header != null && _tryExtractTime(header[0]!) == null) break;
        if (_tryExtractTime(word[0]!) != null) return true;
        offset = word.end;
      }
    }
    return false;
  }

  static bool _hasSectionClose(String source, String section) {
    for (final tag in _xmlTag.allMatches(source)) {
      if (_closingTag.matchAsPrefix(tag[0]!)?[1] != section) continue;
      final rowStart = source.lastIndexOf(_lineBreak, tag.start) + 1;
      if (_lineTime.matchAsPrefix(source, rowStart) == null) return true;
      final rowEnd = source.indexOf(_lineBreak, tag.end);
      if (!_wordTime.hasMatch(
          source.substring(tag.end, rowEnd < 0 ? source.length : rowEnd))) {
        return true;
      }
    }
    return false;
  }

  static bool _hasFormattedHeading(String source) {
    final lineEnd = source.indexOf(_lineBreak);
    if (lineEnd < 0) return false;
    final opening = _xmlTag.matchAsPrefix(source);
    final name = _openingTagName.matchAsPrefix(source)?[1];
    if (name == null ||
        opening == null ||
        opening.end >= lineEnd ||
        opening[0]!.endsWith('/>')) {
      return false;
    }
    // The heading's outer element must close before the first timed rows.
    // Tokenize the full source so quotes and multiline CDATA stay intact.
    var depth = 1;
    for (final tag in _xmlTag.allMatches(source, opening.end)) {
      if (tag.end > lineEnd) break;
      if (_closingTag.matchAsPrefix(tag[0]!)?[1] == name) {
        depth--;
        if (depth == 0) {
          return source.substring(tag.end, lineEnd).trim().isEmpty;
        }
      } else {
        final element = tag[1];
        if (element != null &&
            !element.endsWith('/>') &&
            _openingTagName.matchAsPrefix(element)?[1] == name) {
          depth++;
        }
      }
    }
    return false;
  }

  // Null identifies plain text. Empty XML content signals that the container
  // has no usable track, so its markup cannot be parsed as timed rows.
  static String? _xmlLyricContent(String source, {bool requireTimed = false}) {
    if (!source.startsWith('<')) return null;
    String? first;
    for (final attribute in _contentAttributes(source)) {
      final content = _decodeContent(attribute);
      if (_hasTimedWord(content)) return content;
      first ??= content;
    }
    if (first != null || _qrcRoot.hasMatch(source)) {
      return requireTimed ? '' : first ?? '';
    }
    // Standalone labels and formatted headings can precede plain QRC.
    final section = _sectionLabel.matchAsPrefix(source)?[1]?.trim();
    final plain = section == null
        ? _hasFormattedHeading(source)
        : !_hasSectionClose(source, section);
    return plain ? null : '';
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
    final source = skipLyricXmlProlog(mainLyric);
    final xml = _xmlLyricContent(source, requireTimed: true);
    return xml == null ? _hasTimedWord(source) : xml.isNotEmpty;
  }

  @override
  LyricDocument parse(String mainLyric, {String? translationLyric}) {
    final idTags = <String, String>{};
    final translationMap = LrcParser.extractTranslationMap(translationLyric);
    final lines = <LyricLine>[];
    final source = skipLyricXmlProlog(mainLyric);
    final xml = _xmlLyricContent(source);
    for (final line in splitLyricLines(xml ?? source)) {
      final tag = extractLyricTag(line);
      if (tag != null) {
        idTags[tag.tag] = tag.value;
        continue;
      }
      // In plain text the caller may have chosen QRC to resolve an
      // ambiguous prefix. XML tracks can contain rows from other formats.
      if (xml != null
          ? !_isQrcRow(line)
          : _lineTime.matchAsPrefix(line) == null) {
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
          final time = _readTime(header[0]!);
          if (time == null) break;
          startTime = time.first;
          endTime = time.first + time.second;
          offset = header.end;
        }
        final wordText = line.substring(offset, match.start);
        offset = match.end;
        final time = _readTime(match[0]!);
        if (time == null) continue;
        text.write(wordText);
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

  // Only invoke subclasses when consuming the selected track. Detection and
  // XML track selection use the built-in validation without calling user code.
  Pair<Duration, Duration>? _readTime(String marker) {
    try {
      return extractTime(marker);
    } on FormatException {
      return null;
    }
  }

  Pair<Duration, Duration> extractTime(String time) =>
      _tryExtractTime(time) ??
      (throw FormatException('Invalid QRC time', time));

  static Pair<Duration, Duration>? _tryExtractTime(String time) {
    final match = _timeParts.firstMatch(time);
    if (match == null) return null;
    final start = parseLyricMilliseconds(match[1]!);
    if (start == null) return null;
    final duration = parseLyricMilliseconds(match[2]!, base: start);
    if (duration == null) return null;
    return Pair(
        first: Duration(milliseconds: start),
        second: Duration(milliseconds: duration));
  }
}
