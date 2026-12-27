import 'package:xml/xml.dart';
import 'package:xml/xml_events.dart' show XmlStartElementEvent, parseEvents;

import '../model/lyric_document.dart'
    show LyricDocument, LyricLine, PositionedLyricWord;
import 'lrc_parser.dart';
import 'lyric_parser.dart' show LyricParser;
import 'parser_utils.dart';

// Older xml versions expose numeric decoding errors directly for malformed
// character references in text and attributes.
T? _firstXmlElement<T>(Iterable<T> Function() read) {
  try {
    final elements = read().iterator;
    return elements.moveNext() ? elements.current : null;
  } on XmlException {
    return null;
  } on FormatException {
    return null;
  } on RangeError {
    return null;
  }
}

/// Parses timed Apple Music and AMLL paragraphs and word spans.
///
/// Word times use the song clock. If the first word starts before its
/// paragraph, all word times in that paragraph are treated as offsets.
/// Convert other paragraph-relative timestamps before parsing.
class TtmlParser extends LyricParser {
  @override
  bool canParse(String mainLyric) {
    final source = stripLyricBom(mainLyric).trimLeft();
    if (!source.startsWith('<')) return false;
    // Read only the opening element. QRC can have the same XML preamble.
    final root = _firstXmlElement(
        () => parseEvents(source).whereType<XmlStartElementEvent>());
    if (root == null) return false;
    final name = root.name.split(':').last;
    return name == 'tt' ||
        (name == 'p' && root.attributes.any((a) => a.name == 'begin'));
  }

  @override
  LyricDocument parse(String mainLyric, {String? translationLyric}) {
    final lines = <LyricLine>[];
    final tags = <String, String>{};
    final source = stripLyricBom(mainLyric).trimLeft();
    final root = _firstXmlElement(
        () => XmlDocument.parse(source).children.whereType<XmlElement>());
    if (root == null || (root.name.local != 'tt' && root.name.local != 'p')) {
      return LyricDocument(lines: lines);
    }
    final external = LrcParser.extractTranslationMap(translationLyric);
    final translations = <String, String>{};
    final namespace = root.name.namespaceUri ?? 'http://www.w3.org/ns/ttml';
    var body = root;
    for (final child in root.children.whereType<XmlElement>()) {
      if (!_isContentElement(child, namespace)) continue;
      if (child.name.local == 'head') {
        _readHead(child, namespace, tags, translations);
      } else if (child.name.local == 'body') {
        body = child;
      }
    }
    final paragraphs = root.name.local == 'p'
        ? [root]
        : body.descendants
            .whereType<XmlElement>()
            .where((e) => e.name.local == 'p');
    for (final p in paragraphs) {
      if (_isAuxiliaryParagraph(p, namespace)) continue;
      final content = _Paragraph(namespace);
      final text = content.read(p);
      var words = content.words;
      final start = _time(p.getAttribute('begin')) ?? inferLineStart(words);
      if (start == null || text.trim().isEmpty) continue;
      // Apple Music uses absolute times. Some TTML writers restart the
      // word clock in each paragraph, before the paragraph's own start.
      if (words.isNotEmpty && words.first.start < start) {
        words = <PositionedLyricWord>[];
        for (final word in content.words) {
          final begin = _addTime(start, word.start);
          if (begin == null) continue;
          words.add(PositionedLyricWord(
            textOffset: word.textOffset,
            text: word.text,
            start: begin,
            end: _addTime(start, word.end),
          ));
        }
      }
      final end = _end(p, start) ?? inferLineEnd(words);
      lines.add(LyricLine(
        start: start,
        end: end,
        text: text,
        words: words.isEmpty ? null : words,
        translation:
            LrcParser.findTranslation(external, start.inMilliseconds, 10) ??
                content.translation ??
                translations[_attribute(p, 'key')],
      ));
    }
    return LyricDocument(lines: lines, tags: tags);
  }

  static void _readHead(XmlElement head, String namespace,
      Map<String, String> tags, Map<String, String> translations) {
    const keys = {'musicName': 'ti', 'artists': 'ar', 'album': 'al'};
    for (final element in head.descendants.whereType<XmlElement>()) {
      if (element.name.local == 'meta') {
        final key = keys[element.getAttribute('key')];
        final value = element.getAttribute('value');
        if (key != null && value != null) tags[key] = value;
      } else if (element.name.local == 'translation') {
        for (final entry in element.children.whereType<XmlElement>()) {
          final key = entry.getAttribute('for');
          if (entry.name.local == 'text' &&
              key != null &&
              !translations.containsKey(key)) {
            final value = _readTranslation(entry, namespace);
            if (value != null) translations[key] = value;
          }
        }
      }
    }
  }
}

String? _attribute(XmlElement element, String name) {
  for (final attribute in element.attributes) {
    if (attribute.name.local == name) return attribute.value;
  }
  return null;
}

// Accept HH:MM:SS.fff, MM:SS.fff, bare seconds and TTML offset units.
final _clock = RegExp(
  r'^(?:(?:(\d+):)?(\d+):)?(\d+(?:\.\d+)?|\.\d+)(ms|s|m|h)?$',
);
const _units = {
  'h': Duration.microsecondsPerHour,
  'm': Duration.microsecondsPerMinute,
  's': Duration.microsecondsPerSecond,
  'ms': Duration.microsecondsPerMillisecond,
};

Duration? _time(String? value) {
  if (value == null) return null;
  final match = _clock.firstMatch(value.trim());
  if (match == null || (match[2] != null && match[4] != null)) return null;
  final hours = double.parse(match[1] ?? '0');
  final minutes = double.parse(match[2] ?? '0');
  final amount = double.parse(match[3]!);
  if ((match[1] != null && minutes >= 60) ||
      (match[2] != null && amount >= 60)) {
    return null;
  }
  final micros = hours * Duration.microsecondsPerHour +
      minutes * Duration.microsecondsPerMinute +
      amount * _units[match[4] ?? 's']!;
  if (!micros.isFinite || micros > maxLyricMicroseconds) return null;
  return Duration(microseconds: micros.round());
}

// Relative clocks and durations must fit the same exact microsecond range
// as an absolute timestamp, including after conversion on the web.
Duration? _addTime(Duration start, Duration? offset) {
  if (offset == null ||
      offset.inMicroseconds > maxLyricMicroseconds - start.inMicroseconds) {
    return null;
  }
  return start + offset;
}

Duration? _end(XmlElement element, Duration start) {
  final end = _time(element.getAttribute('end'));
  if (end != null && end >= start) return end;
  return _addTime(start, _time(element.getAttribute('dur')));
}

const _auxiliaryRoles = {'x-translation', 'x-roman', 'x-bg'};
final _roleSeparator = RegExp(r'\s+');

String? _auxiliaryRole(XmlElement element) {
  final roles = _attribute(element, 'role');
  if (roles == null) return null;
  for (final role in roles.split(_roleSeparator)) {
    if (_auxiliaryRoles.contains(role)) return role;
  }
  return null;
}

// Allow unqualified lyrics and aliases of the document namespace.
bool _isContentElement(XmlElement element, String namespace) {
  final uri = element.name.namespaceUri;
  return uri == null || uri.isEmpty || uri == namespace;
}

// Metadata may contain timed paragraphs even inside a lyric div. Also
// exclude the head when a bodyless document is read from its root.
bool _isAuxiliaryParagraph(XmlElement paragraph, String namespace) {
  for (XmlElement? node = paragraph; node != null; node = node.parentElement) {
    if (node.name.local == 'head' ||
        node.name.local == 'metadata' ||
        !_isContentElement(node, namespace) ||
        _auxiliaryRole(node) != null) {
      return true;
    }
  }
  return false;
}

String? _readTranslation(XmlElement element, String namespace) {
  final text = _Paragraph(namespace).read(element);
  return isTranslationPlaceholder(text) ? null : text;
}

class _Paragraph {
  _Paragraph(this.namespace);

  final String namespace;

  // Remove the surrounding line breaks and indentation in pretty-printed XML.
  // Literal spaces between spans still belong to the lyric.
  static final _indent = RegExp(r'^\s*[\r\n]\s*|[\r\n]\s*$');
  final words = <PositionedLyricWord>[];
  String? translation;

  static bool _preservesSpace(XmlElement element) {
    for (XmlElement? node = element; node != null; node = node.parentElement) {
      final space = node.getAttribute('xml:space');
      if (space == 'preserve') return true;
      if (space == 'default') return false;
    }
    return false;
  }

  String read(XmlElement element, [int offset = 0]) {
    final text = StringBuffer();
    for (final node in element.children) {
      if (node is XmlElement && !_isContentElement(node, namespace)) continue;
      if (node is XmlText || node is XmlCDATA) {
        // xml <6.3 has no value getter on text or CDATA.
        // ignore: deprecated_member_use
        final value = node.text;
        final trimIndent = node is XmlText &&
            (value.contains('\n') || value.contains('\r')) &&
            !_preservesSpace(element);
        text.write(trimIndent ? value.replaceAll(_indent, '') : value);
      } else if (node is XmlElement && node.name.local == 'br') {
        text.write('\n');
      } else if (node is XmlElement && node.name.local == 'span') {
        final role = _auxiliaryRole(node);
        final ruby = _attribute(node, 'ruby');
        if (role == 'x-translation') {
          translation ??= _readTranslation(node, namespace);
          continue;
        }
        if (role != null ||
            ruby == 'text' ||
            ruby == 'textContainer' ||
            ruby == 'delimiter') {
          continue;
        }
        final count = words.length;
        final textOffset = offset + text.length;
        final part = read(node, textOffset);
        text.write(part);
        final start = _time(node.getAttribute('begin'));
        if (start == null || part.trim().isEmpty) continue;
        final end = _end(node, start);
        if (count == words.length) {
          words.add(PositionedLyricWord(
              textOffset: textOffset, text: part, start: start, end: end));
        } else {
          _timeRemainingText(count, part, textOffset, start, end);
        }
      }
    }
    return text.toString();
  }

  // Descendants own their text. Only intervening lyrics inherit this span's
  // interval, so a wrapper around timed syllables adds no duplicate words.
  void _timeRemainingText(
      int first, String text, int offset, Duration start, Duration? end) {
    final children = words.sublist(first);
    words.removeRange(first, words.length);
    var from = 0;
    void addUntil(int to) {
      if (from == to) return;
      final part = text.substring(from, to);
      if (part.trim().isEmpty) return;
      words.add(PositionedLyricWord(
          textOffset: offset + from, text: part, start: start, end: end));
    }

    for (final child in children) {
      final at = child.textOffset - offset;
      addUntil(at);
      words.add(child);
      from = at + child.text.length;
    }
    addUntil(text.length);
  }
}
