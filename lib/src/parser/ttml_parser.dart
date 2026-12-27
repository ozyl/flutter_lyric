import 'package:xml/xml.dart';
import 'package:xml/xml_events.dart' show XmlStartElementEvent, parseEvents;

import '../model/lyric_document.dart'
    show LyricDocument, LyricLine, PositionedLyricWord;
import 'lrc_parser.dart';
import 'lyric_parser.dart' show LyricParser;
import 'parser_utils.dart';

/// Parses timed Apple Music and AMLL paragraphs and word spans.
class TtmlParser extends LyricParser {
  @override
  bool canParse(String mainLyric) {
    final source = stripLyricBom(mainLyric).trimLeft();
    if (!source.startsWith('<')) return false;
    // Read only the opening element. QRC can have the same XML preamble.
    try {
      for (final root
          in parseEvents(source).whereType<XmlStartElementEvent>()) {
        final name = root.name.split(':').last;
        return name == 'tt' ||
            (name == 'p' && root.attributes.any((a) => a.name == 'begin'));
      }
    } on XmlException {
      return false;
    }
    return false;
  }

  @override
  LyricDocument parse(String mainLyric, {String? translationLyric}) {
    final lines = <LyricLine>[];
    final tags = <String, String>{};
    final source = stripLyricBom(mainLyric).trimLeft();
    final XmlElement root;
    try {
      final xml = XmlDocument.parse(source);
      if (xml.children.whereType<XmlElement>().isEmpty) {
        return LyricDocument(lines: lines);
      }
      root = xml.rootElement;
    } on XmlException {
      return LyricDocument(lines: lines);
    }

    if (root.name.local != 'tt' && root.name.local != 'p') {
      return LyricDocument(lines: lines);
    }
    final external = LrcParser.extractTranslationMap(translationLyric);
    final translations = <String, String>{};
    var body = root;
    for (final child in root.children.whereType<XmlElement>()) {
      if (child.name.local == 'head') {
        _readHead(child, tags, translations);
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
      if (_auxiliaryRoles.contains(_attribute(p, 'role'))) continue;
      final content = _Paragraph();
      final text = content.read(p);
      final words = content.words;
      final start = _time(p.getAttribute('begin')) ??
          (words.isEmpty ? null : words.first.start);
      if (start == null || text.isEmpty) continue;
      // Apple Music uses absolute times. Some TTML writers restart the
      // word clock in each paragraph, before the paragraph's own start.
      if (words.isNotEmpty && words.first.start < start) {
        for (var i = 0; i < words.length; i++) {
          final word = words[i];
          words[i] = PositionedLyricWord(
            textOffset: word.textOffset,
            text: word.text,
            start: start + word.start,
            end: word.end == null ? null : start + word.end!,
          );
        }
      }
      final end = _end(p, start) ?? (words.isEmpty ? null : words.last.end);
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

  static void _readHead(XmlElement head, Map<String, String> tags,
      Map<String, String> translations) {
    const keys = {'musicName': 'ti', 'artists': 'ar', 'album': 'al'};
    for (final element in head.descendants.whereType<XmlElement>()) {
      if (element.name.local == 'meta') {
        final key = keys[element.getAttribute('key')];
        final value = element.getAttribute('value');
        if (key != null && value != null) tags[key] = value;
      } else if (element.name.local == 'translation') {
        for (final entry in element.children.whereType<XmlElement>()) {
          final key = entry.getAttribute('for');
          if (entry.name.local == 'text' && key != null) {
            translations.putIfAbsent(key, () => _Paragraph().read(entry));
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
  if (!micros.isFinite || micros > 9007199254740991) return null;
  return Duration(microseconds: micros.round());
}

Duration? _end(XmlElement element, Duration start) {
  final end = _time(element.getAttribute('end'));
  if (end != null && end >= start) return end;
  final duration = _time(element.getAttribute('dur'));
  return duration == null ? null : start + duration;
}

const _auxiliaryRoles = {'x-translation', 'x-roman', 'x-bg'};

class _Paragraph {
  // Remove the surrounding line breaks and indentation in pretty-printed XML.
  // Literal spaces between spans still belong to the lyric.
  static final _indent = RegExp(r'^\s*[\r\n]\s*|[\r\n]\s*$');
  final words = <PositionedLyricWord>[];
  String? translation;

  String read(XmlElement element, [int offset = 0]) {
    final text = StringBuffer();
    for (final node in element.children) {
      if (node is XmlText || node is XmlCDATA) {
        // xml <6.3 has no value getter on text or CDATA.
        // ignore: deprecated_member_use
        final value = node.text;
        text.write(node is XmlText ? value.replaceAll(_indent, '') : value);
      } else if (node is XmlElement && node.name.local == 'br') {
        text.write('\n');
      } else if (node is XmlElement && node.name.local == 'span') {
        final role = _attribute(node, 'role');
        final ruby = _attribute(node, 'ruby');
        if (role == 'x-translation') {
          translation ??= _Paragraph().read(node);
          continue;
        }
        if (_auxiliaryRoles.contains(role) ||
            ruby == 'text' ||
            ruby == 'textContainer') {
          continue;
        }
        final count = words.length;
        final textOffset = offset + text.length;
        final part = read(node, textOffset);
        text.write(part);
        // A timed wrapper may contain separately timed syllables.
        if (part.isEmpty || count != words.length) continue;
        final start = _time(node.getAttribute('begin'));
        if (start != null) {
          words.add(PositionedLyricWord(
              textOffset: textOffset,
              text: part,
              start: start,
              end: _end(node, start)));
        }
      }
    }
    return text.toString();
  }
}
