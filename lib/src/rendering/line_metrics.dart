import 'dart:ui' as ui;
import 'package:flutter/widgets.dart';
import '../model/lyric_document.dart';
import '../compat/painting.dart';
import 'lyric_word_layout.dart';

// 单行测量结果
class LineMetrics {
  final LyricLine line;
  // A continuous left-to-right sweep cannot follow overlapping words,
  // untimed text or a right-to-left run inside a paragraph.
  late final bool _hasGapsOrOverlap = _checkWordCoverage();
  bool _hasRtl = false;

  bool get needsSeparateHighlights {
    if (_hasGapsOrOverlap) return true;
    _ensureWordMetrics();
    return _hasRtl;
  }

  bool _checkWordCoverage() {
    final words = line.words;
    if (words == null) return false;
    var offset = 0;
    LyricWord? previous;
    for (final word in words) {
      if (word.text.isEmpty) continue;
      final begin = lyricWordOffset(line.text, word, offset);
      if (begin < 0) continue;
      if (begin > offset &&
          line.text.substring(offset, begin).trim().isNotEmpty) {
        return true;
      }
      if (previous != null) {
        final end = previous.end;
        if (word.start < previous.start ||
            (end == null ? word.start == previous.start : word.start < end)) {
          return true;
        }
      }
      offset = begin + word.text.length;
      previous = word;
    }
    return offset > 0 &&
        offset < line.text.length &&
        line.text.substring(offset).trim().isNotEmpty;
  }

  final TextPainter textPainter;
  final TextPainter translationTextPainter;
  TextPainter? _activeTextPainter;
  TextPainter? _activeTranslationTextPainter;
  TextStyle? _activeTranslationStyle;
  TextPainter? _textMaskPainter;
  TextPainter? _activeMaskPainter;
  double? _height, _width, _activeWidth, _activeHeight;
  double? _translationWidth, _translationHeight;
  List<ui.LineMetrics>? _activeMetrics, _metrics;
  List<WordMetrics>? _words;
  bool _wordsComputed = true;
  bool _disposed = false;
  double? _maxWidth;
  LyricWordLine? _normalWordLine, _activeWordLine;
  bool get debugWordLineComputed =>
      _normalWordLine != null || _activeWordLine != null;
  bool get debugSegmentsComputed =>
      (_normalWordLine?.debugSegmentsComputed ?? false) ||
      (_activeWordLine?.debugSegmentsComputed ?? false);
  bool get debugCharactersComputed =>
      (_normalWordLine?.debugCharactersComputed ?? false) ||
      (_activeWordLine?.debugCharactersComputed ?? false);
  bool get debugWordMaskComputed =>
      (_normalWordLine?.debugMaskComputed ?? false) ||
      (_activeWordLine?.debugMaskComputed ?? false);
  LyricWordLine wordLine(
      ResolvedWordStyle style, Duration? nextStart, bool active) {
    if (active) {
      return _activeWordLine ??= LyricWordLine(
          line, style, _maxWidth!, nextStart,
          paragraph: activeTextPainter,
          translationParagraph: line.translation?.isNotEmpty == true
              ? activeTranslationTextPainter
              : null);
    }
    return _normalWordLine ??= LyricWordLine(line, style, _maxWidth!, nextStart,
        paragraph: textPainter, translationParagraph: translationTextPainter);
  }

  void _clearWordLines() {
    _normalWordLine?.dispose();
    _activeWordLine?.dispose();
    _normalWordLine = _activeWordLine = null;
  }

  TextStyle? _activeStyle;

  double get height => _height ??= textPainter.height;
  double get width => _width ??= textPainter.width;
  double get activeWidth => _activeWidth ??= activeTextPainter.width;
  double get activeHeight => _activeHeight ??= activeTextPainter.height;
  TextPainter get activeTranslationTextPainter {
    assert(!_disposed);
    return _activeTranslationTextPainter ??= (TextPainter(
      text: line.translation == null
          ? null
          : TextSpan(text: line.translation, style: _activeTranslationStyle),
      textAlign: textPainter.textAlign,
      textDirection: textPainter.textDirection,
      // ignore: deprecated_member_use
      textScaleFactor: textPainter.textScaleFactor, locale: textPainter.locale,
    )..layout(maxWidth: _maxWidth!));
  }

  double get activeTranslationHeight => line.translation?.isNotEmpty == true
      ? activeTranslationTextPainter.height
      : 0;
  double get translationWidth => _translationWidth ??=
      translationTextPainter.text == null ? 0 : translationTextPainter.width;
  double get translationHeight => _translationHeight ??=
      translationTextPainter.text == null ? 0 : translationTextPainter.height;
  List<ui.LineMetrics> get metrics =>
      _metrics ??= textPainter.computeLineMetrics();
  List<ui.LineMetrics> get activeMetrics =>
      _activeMetrics ??= activeTextPainter.computeLineMetrics();

  TextPainter get activeTextPainter {
    assert(!_disposed);
    return _activeTextPainter ??= (TextPainter(
      text: TextSpan(text: line.text, style: _activeStyle),
      textAlign: textPainter.textAlign,
      textDirection: textPainter.textDirection,
      // ignore: deprecated_member_use
      textScaleFactor: textPainter.textScaleFactor, locale: textPainter.locale,
    )..layout(maxWidth: _maxWidth!));
  }

  TextPainter get textMaskPainter {
    assert(!_disposed);
    return _textMaskPainter ??=
        createHighlightMaskPainter(textPainter, _maxWidth!);
  }

  TextPainter get activeMaskPainter {
    assert(!_disposed);
    return _activeMaskPainter ??=
        createHighlightMaskPainter(activeTextPainter, _maxWidth!);
  }

  List<WordMetrics>? get words {
    _ensureWordMetrics();
    return _words;
  }

  void _ensureWordMetrics() {
    assert(!_disposed);
    if (!_wordsComputed) {
      _words = _calcWordMetrics();
      _wordsComputed = true;
    }
  }

  Iterable<TextPainter> get _initializedPainters sync* {
    yield textPainter;
    yield translationTextPainter;
    if (_activeTranslationTextPainter != null) {
      yield _activeTranslationTextPainter!;
    }
    if (_activeTextPainter != null) yield _activeTextPainter!;
    if (_textMaskPainter != null) yield _textMaskPainter!;
    if (_activeMaskPainter != null) yield _activeMaskPainter!;
  }

  @visibleForTesting
  int get debugPainterCount => _initializedPainters.length;

  @visibleForTesting
  bool get debugWordMetricsComputed => _wordsComputed;

  /// Normal and translation painters have already been laid out for exact
  /// scrolling geometry. Everything used only for highlighting is cached on
  /// first access, so offscreen lines need no active/mask paragraphs or boxes.
  LineMetrics.lazy({
    required this.line,
    required this.textPainter,
    required this.translationTextPainter,
    required TextStyle activeStyle,
    required TextStyle activeTranslationStyle,
    required double maxWidth,
  })  : _activeStyle = activeStyle,
        _activeTranslationStyle = activeTranslationStyle,
        _maxWidth = maxWidth,
        _wordsComputed = false;

  /// Changes paint-only styles without initializing deferred paragraphs.
  void updatePaintStyles({
    required TextStyle textStyle,
    required TextStyle activeStyle,
    required TextStyle activeTranslationStyle,
    required TextStyle translationStyle,
  }) {
    _clearWordLines();
    textPainter.text = TextSpan(text: line.text, style: textStyle);
    _activeStyle = activeStyle;
    _activeTranslationStyle = activeTranslationStyle;
    _activeTranslationTextPainter?.text =
        TextSpan(text: line.translation, style: activeTranslationStyle);
    _activeTextPainter?.text = TextSpan(text: line.text, style: activeStyle);
    _textMaskPainter?.text =
        buildHighlightMaskTextSpan(TextSpan(text: line.text, style: textStyle));
    _activeMaskPainter?.text = buildHighlightMaskTextSpan(
        TextSpan(text: line.text, style: activeStyle));
    if (line.translation != null) {
      translationTextPainter.text =
          TextSpan(text: line.translation, style: translationStyle);
    }
    // Replacing a mask's foreground Paint invalidates layout even on Flutter
    // versions that retain it for color-only changes. Validate every initialized
    // painter; layout() reuses valid geometry and leaves deferred painters alone.
    for (final painter in _initializedPainters) {
      if (painter.text != null) painter.layout(maxWidth: _maxWidth!);
    }
  }

  /// Re-measures initialized paragraphs after a system font change. Deferred
  /// paragraphs will pick up the current fonts when first accessed.
  void relayout(double maxWidth) {
    _clearWordLines();
    _maxWidth = maxWidth;
    for (final painter in _initializedPainters) {
      painter.markNeedsLayout();
      if (painter.text != null) painter.layout(maxWidth: maxWidth);
    }
    _height = _width = _activeHeight = _activeWidth = null;
    _translationHeight = _translationWidth = null;
    _metrics = _activeMetrics = null;
    _words = null;
    _hasRtl = false;
    _wordsComputed = false;
  }

  /// Releases only initialized resources, without creating deferred painters.
  void dispose() {
    if (_disposed) return;
    for (final painter in _initializedPainters) {
      disposeTextPainter(painter);
    }
    _clearWordLines();
    _disposed = true;
  }

  static TextPainter createHighlightMaskPainter(
      TextPainter sourcePainter, double maxWidth) {
    return TextPainter(
      text: buildHighlightMaskTextSpan(sourcePainter.text! as TextSpan),
      textAlign: sourcePainter.textAlign,
      textDirection: sourcePainter.textDirection,
      // ignore: deprecated_member_use
      textScaleFactor: sourcePainter.textScaleFactor,
      locale: sourcePainter.locale,
    )..layout(maxWidth: maxWidth);
  }

  static TextSpan buildHighlightMaskTextSpan(TextSpan source) {
    return TextSpan(
      text: source.text,
      children: source.children?.map((child) {
        return child is TextSpan ? buildHighlightMaskTextSpan(child) : child;
      }).toList(),
      // Neutral coverage avoids color-dependent glyph antialiasing.
      style: source.style
          ?.copyWith(foreground: Paint()..color = const Color(0xFFFFFFFF)),
    );
  }

  static final _whitespace = RegExp(r'\s');

  // Spaces both inside and between timed spans can have selection boxes
  // beyond a soft wrap. Only advance by the visible part of each row.
  Size _selectionSize(TextPainter painter, TextSelection selection,
      List<ui.LineMetrics>? rows) {
    var width = 0.0;
    var height = 0.0;
    for (final box in painter.getBoxesForSelection(selection)) {
      // Reuse the engine's resolved run direction during width measurement.
      if (box.direction == TextDirection.rtl) _hasRtl = true;
      final visible = rows == null ? box : visibleLyricBox(rows, box);
      width += visible.right - visible.left;
      final boxHeight = box.bottom - box.top;
      if (boxHeight > height) height = boxHeight;
    }
    return Size(width, height);
  }

  List<WordMetrics>? _calcWordMetrics() {
    var currentOffset = 0;
    return line.words?.map((word) {
      final wordStart = lyricWordOffset(line.text, word, currentOffset);
      if (wordStart == -1) {
        return WordMetrics(
          word: word,
          width: 0,
          height: height,
          highlightWidth: 0,
          highlightHeight: activeHeight,
        );
      }
      final gap = wordStart > currentOffset
          ? TextSelection(baseOffset: currentOffset, extentOffset: wordStart)
          : null;
      final wordEnd = wordStart + word.text.length;
      currentOffset = wordEnd;
      final selection =
          TextSelection(baseOffset: wordStart, extentOffset: wordEnd);
      // Preserve deferred row measurement for words without whitespace.
      final clip = _whitespace.hasMatch(word.text);
      final normal =
          _selectionSize(textPainter, selection, clip ? metrics : null);
      final active = _selectionSize(
          activeTextPainter, selection, clip ? activeMetrics : null);
      final gapWidth =
          gap == null ? 0.0 : _selectionSize(textPainter, gap, metrics).width;
      return WordMetrics(
        word: word,
        gapWidth: gapWidth,
        highlightGapWidth: gap == null
            ? gapWidth
            : _selectionSize(activeTextPainter, gap, activeMetrics).width,
        width: normal.width,
        height: normal.height,
        highlightWidth: active.width,
        highlightHeight: active.height,
      );
    }).toList();
  }

  @override
  String toString() {
    // Diagnostics must not initialize deferred paragraphs or word bounds.
    return 'LineMetrics(line: $line, height: $_height, width: $_width, highlightWidth: $_activeWidth, highlightHeight: $_activeHeight, translationWidth: $_translationWidth, translationHeight: $_translationHeight, words: $_words)';
  }
}

class WordMetrics {
  final double gapWidth;
  final double highlightGapWidth;
  final double width;
  final double height;
  final LyricWord word;
  final double highlightWidth;
  final double highlightHeight;

  WordMetrics({
    required this.word,
    this.gapWidth = 0,
    this.highlightGapWidth = 0,
    required this.width,
    required this.height,
    required this.highlightWidth,
    required this.highlightHeight,
  });

  @override
  String toString() {
    return 'WordMetrics(word: $word, width: $width, height: $height, highlightWidth: $highlightWidth, highlightHeight: $highlightHeight)';
  }
}
