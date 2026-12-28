import 'dart:math' show max;

import '../model/lyric_document.dart' show LyricDocument;

import 'fallback_parser.dart';
import 'inline_lrc_parser.dart';
import 'krc_parser.dart';
import 'lrc_parser.dart';
import 'lyricify_parser.dart';
import 'parser_utils.dart';
import 'qrc_parser.dart';
import 'ttml_parser.dart';
import 'yrc_parser.dart';

export '../model/pair.dart' show Pair;
export 'fallback_parser.dart' show FallbackParser;
export 'inline_lrc_parser.dart' show EnhancedLrcParser, EslrcParser, SplParser;
export 'krc_parser.dart' show KrcParser;
export 'lrc_line.dart' show LrcLine;
export 'lrc_parser.dart' show LrcParser;
export 'lyricify_parser.dart' show LylParser, LysParser;
export 'qrc_parser.dart' show QrcParser;
export 'ttml_parser.dart' show TtmlParser;
export 'yrc_parser.dart' show YrcParser;

/// Converts a text lyric source to a timed document.
abstract class LyricParser {
  // Keep TTML text out of the line-based detectors without retaining the XML
  // parser in default builds. Match a tt root or a p with a real begin
  // attribute, skipping other quoted attribute values.
  static final _ttmlRoot = RegExp(
    r'''^<(?:[^\s<>:/]+:)?(?:tt(?=[\s/>])|p(?=\s)'''
    r'''(?:[^<>"']|"[^"]*"|'[^']*')*?\sbegin\s*=\s*["'])''',
  );

  /// Whether the source has the identifying markers of this format.
  bool canParse(String mainLyric);

  /// Returns an auto-detecting parser for TTML and all nine default formats.
  ///
  /// Pass it as `parser` to [LyricDocument.parse] or `LyricController.load`.
  /// It does not change the behavior of other calls. For TTML alone, use
  /// [TtmlParser] directly.
  static LyricParser withTtml() => _WithTtmlParser();

  /// Detects the built-in formats excluding TTML by default.
  /// Use [withTtml] to also detect TTML.
  ///
  /// A custom list replaces the defaults and keeps first-match precedence.
  static LyricDocument autoDetect(
    String mainLyric, {
    String? translationLyric,
    List<LyricParser>? parsers,
  }) {
    // Declarations can contain timing markers. Skip only the XML prolog so
    // comments in the timed text stay literal.
    final source = parsers == null ? skipLyricXmlProlog(mainLyric) : mainLyric;
    final parser = parsers == null
        ? detectLyricParser(source)
        : parsers.firstWhere((parser) => parser.canParse(source));
    return parser.parse(source, translationLyric: translationLyric);
  }

  /// 解析主歌词，可选传入副歌词文本
  LyricDocument parse(String mainLyric, {String? translationLyric});
}

// Internal detection entry point, also used by the standalone benchmark.
LyricParser detectLyricParser(String source) {
  if (LyricParser._ttmlRoot.hasMatch(source)) return FallbackParser();
  // A line in another LyricContent track can look like a complete file.
  // Only QRC's track selection can decide which lines belong to the song.
  if (hasQrcXmlTracks(source)) {
    final qrc = QrcParser();
    return qrc.canParse(source) ? qrc : FallbackParser();
  }

  final lrc = LrcDetection();
  final lys = LysParser();
  var declaredLyl = false, hasRange = false;
  var lysRows = 0, krcRows = 0, yrcRows = 0, qrcRows = 0;

  for (final line in splitLyricLines(source)) {
    // LineSplitter keeps Unicode separators within a source line. The
    // multiline patterns can still recognize declarations after them.
    final separator = line.contains('\u2028') || line.contains('\u2029');
    final header = millisecondHeader.matchAsPrefix(line);
    declaredLyl = declaredLyl ||
        (separator
            ? lylDeclaration.hasMatch(line)
            : lylDeclaration.matchAsPrefix(line) != null);
    hasRange = hasRange || (header != null && isLylRange(header));
    if (declaredLyl && hasRange) return LylParser();

    if ((separator || line.length > 2 && line[2] == ']') &&
        lys.canParse(line)) {
      lysRows++;
    } else if (header != null) {
      final format = timedFormat(line, header);
      if (format == TimedFormat.krc) krcRows++;
      if (format == TimedFormat.yrc) yrcRows++;
      if (format == TimedFormat.qrc) qrcRows++;
    } else {
      lrc.add(line);
      continue;
    }
    lrc.endTranslation();
  }

  // Count source lines, not syllables or repeated timestamps.
  final best = [lysRows, krcRows, yrcRows, qrcRows, lrc.count].reduce(max);
  if (best == 0) return FallbackParser();
  if (best == lysRows) return lys;
  if (best == krcRows) return KrcParser();
  if (best == yrcRows) return YrcParser();
  if (best == qrcRows) {
    final qrc = QrcParser();
    if (source.startsWith('<') && !qrc.canParse(source)) {
      return FallbackParser();
    }
    return qrc;
  }
  return lrc.inlineParser ?? LrcParser();
}

class _WithTtmlParser extends LyricParser {
  final _ttml = TtmlParser();

  // Inspect the XML root before looking for timing markers in its text.
  @override
  bool canParse(String mainLyric) =>
      _ttml.canParse(mainLyric) ||
      detectLyricParser(skipLyricXmlProlog(mainLyric)) is! FallbackParser;

  @override
  LyricDocument parse(String mainLyric, {String? translationLyric}) {
    if (_ttml.canParse(mainLyric)) {
      return _ttml.parse(mainLyric, translationLyric: translationLyric);
    }
    return LyricParser.autoDetect(mainLyric,
        translationLyric: translationLyric);
  }
}
