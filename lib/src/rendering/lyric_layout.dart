import 'dart:math' as math;
import 'package:flutter/rendering.dart';
import '../model/lyric_document.dart';
import '../preset/lyric_effects.dart';
import 'line_metrics.dart';
import 'lyric_camera.dart';
import 'resolved_preset.dart';
import 'lyric_word_layout.dart';

/// Geometry and paragraph ownership for one view. Active-only layouts allocate
/// one entry; scrollable layouts measure normal paragraphs and defer highlights.
class LyricLayout {
  final List<LineMetrics> metrics;
  ResolvedPreset style;
  Size _viewSize;
  Size get viewSize => _viewSize;
  final int firstIndex;
  final Map<int, Duration?> _nextStarts;

  /// The visible countdown row before its next lyric. Hidden countdowns do not
  /// contribute to lyric positions or content height.
  int? countdownIndex;
  double get countdownExtent => countdownIndex == null
      ? 0
      : style.preset.countdown.height + style.preset.countdown.spacing;
  late final List<double> _starts = _computeStarts();

  LyricLayout._(this.metrics, this.style, this._viewSize, this.firstIndex,
      this._nextStarts);

  factory LyricLayout.compute(
      LyricDocument document, ResolvedPreset style, Size viewSize,
      {int? onlyIndex, int? lastLyricIndex}) {
    final lines =
        onlyIndex == null ? document.lines : [document.lines[onlyIndex]];
    final width = math.max(0.0, viewSize.width - style.padding.horizontal);
    final activeOnly = onlyIndex != null && style.singleStyle;
    final useActive =
        activeOnly || style.preset.layout.layoutMode == LyricLayoutMode.fixed;
    TextPainter painter(String? text, TextStyle textStyle) {
      final result = TextPainter(
        text: text == null ? null : TextSpan(text: text, style: textStyle),
        textAlign: style.preset.layout.textAlign,
        textDirection: style.direction,
        // ignore: deprecated_member_use
        textScaleFactor: style.textScaleFactor, locale: style.locale,
      );
      // Empty primary entries still occupy one line (e.g. an instrumental gap).
      if (text != null) {
        result.layout(maxWidth: width);
      }
      return result;
    }

    final nextStarts = <int, Duration?>{};
    if (onlyIndex != null) {
      final line = document.lines[onlyIndex];
      var low = onlyIndex + 1;
      var high = document.lines.length;
      while (low < high) {
        final middle = low + ((high - low) >> 1);
        if (document.lines[middle].start <= line.start) {
          low = middle + 1;
        } else {
          high = middle;
        }
      }
      if (low < document.lines.length) {
        // A late silence marker can outlast the shot. Bound only simulated
        // graphemes, leaving real words and unbounded lines unchanged.
        final limit = onlyIndex == lastLyricIndex &&
            style.simulateUntilCameraExit &&
            line.words?.isNotEmpty != true;
        nextStarts[onlyIndex] = limit
            ? LyricCameraShot.lastLineEnd(document.lines, onlyIndex,
                showTranslation: style.preset.text.showTranslation)
            : document.lines[low].start;
      }
    } else {
      Duration? next;
      for (var i = lines.length - 1; i >= 0; i--) {
        if (i + 1 < lines.length && lines[i + 1].start > lines[i].start) {
          next = lines[i + 1].start;
        }
        nextStarts[i] = next;
      }
    }
    return LyricLayout._(
        lines
            .map((line) => LineMetrics.lazy(
                  line: line,
                  activeOnly: activeOnly,
                  textPainter: painter(line.text,
                      useActive ? style.activeTextStyle : style.textStyle),
                  translationTextPainter: painter(
                      !style.preset.text.showTranslation ||
                              line.translation?.isEmpty == true
                          ? null
                          : line.translation,
                      useActive
                          ? style.activeTranslationTextStyle
                          : style.translationTextStyle),
                  activeStyle: style.activeTextStyle,
                  activeTranslationStyle: style.activeTranslationTextStyle,
                  maxWidth: width,
                ))
            .toList(),
        style,
        viewSize,
        onlyIndex ?? 0,
        nextStarts);
  }

  double get contentWidth =>
      math.max(0, viewSize.width - style.padding.horizontal);
  int localIndex(int index) => index - firstIndex;
  bool contains(int index) =>
      index >= firstIndex && index < firstIndex + metrics.length;
  LineMetrics metric(int index) => metrics[localIndex(index)];
  List<double> _computeStarts() {
    final result = <double>[0];
    for (var i = 0; i < metrics.length; i++) {
      result.add(result.last +
          getLineHeight(false, i + firstIndex) +
          style.preset.layout.lineSpacing);
    }
    return result;
  }

  double _delta(int active) => !fixed && contains(active)
      ? getLineHeight(true, active) - getLineHeight(false, active)
      : 0;

  double lineTop(int index, int active) =>
      _starts[localIndex(index)] +
      (countdownIndex != null && index >= countdownIndex!
          ? countdownExtent
          : 0) +
      (contains(active) && active < index ? _delta(active) : 0);

  double countdownTop(int nextIndex, int active) =>
      lineTop(nextIndex, active) - countdownExtent;
  late final double maxNormalHeight = metrics.fold<double>(
      0,
      (height, metric) => math.max(
          height,
          metric.height +
              metric.translationHeight +
              style.preset.layout.translationSpacing +
              headroom +
              style.preset.motion.wordEffects.floatAmplitude));
  bool get fixed => style.preset.layout.layoutMode == LyricLayoutMode.fixed;
  double get headroom => style.preset.motion.wordEffects.extent;
  LyricWordLine wordLine(int index, bool active) => metric(index).wordLine(
      ResolvedWordStyle(
          text: active || fixed ? style.activeTextStyle : style.textStyle,
          translation: active || fixed
              ? style.activeTranslationTextStyle
              : style.translationTextStyle,
          direction: style.direction,
          textAlign: style.preset.layout.textAlign,
          textScale: style.textScaleFactor,
          locale: style.locale,
          effects: style.preset.motion.wordEffects,
          translationSpacing: style.preset.layout.translationSpacing),
      _nextStarts[index],
      active || fixed);

  bool usesWordPainter(int index) =>
      fixed ||
      style.preset.motion.wordEffects.enabled ||
      (style.preset.effects.highlight.enabled &&
          metric(index).needsSeparateHighlights);

  /// Width along the wrapped paragraph, or zero for independent word masks.
  double highlightWidth(int index, bool active, Duration time) {
    final preset = style.preset;
    if (!preset.effects.highlight.enabled || usesWordPainter(index)) {
      return 0;
    }
    final row = metric(index);
    final words = row.words ?? [];
    final nextLine = _nextStarts[index];
    var width = 0.0;
    for (var i = 0; i < words.length; i++) {
      final word = words[i];
      if (time < word.word.start) continue;
      final end = resolvedWordEnd(row.line, i, nextLine);
      width += active ? word.highlightGapWidth : word.gapWidth;
      var segment = active ? word.highlightWidth : word.width;
      // An instant word also needs to move the fade beyond the final glyph.
      if (i == words.length - 1) {
        segment += preset.effects.highlight.tailFadeWidth;
      }
      final duration = (end - word.word.start).inMicroseconds;
      width += segment *
          (duration <= 0
              ? 1
              : ((time - word.word.start).inMicroseconds / duration)
                  .clamp(0.0, 1.0));
    }
    return width;
  }

  double getLineHeight(bool active, int index) {
    if (!contains(index)) return 0;
    final line = metric(index);
    final main = active ? line.activeHeight : line.height;
    final translation =
        active ? line.activeTranslationHeight : line.translationHeight;
    return headroom +
        style.preset.motion.wordEffects.floatAmplitude +
        main +
        (translation == 0
            ? 0
            : translation + style.preset.layout.translationSpacing);
  }

  double anchorOffsetY(int index, bool active, LyricAnchorTarget target) {
    final line = metric(index);
    final main = active ? line.activeHeight : line.height;
    final translation =
        active ? line.activeTranslationHeight : line.translationHeight;
    if (translation == 0 || target == LyricAnchorTarget.mainText) {
      return headroom + main / 2;
    }
    if (target == LyricAnchorTarget.translationText) {
      return headroom +
          style.preset.motion.wordEffects.floatAmplitude +
          main +
          style.preset.layout.translationSpacing +
          translation / 2;
    }
    return getLineHeight(active, index) / 2;
  }

  double lineOffsetY(int index, int active, LyricAnchor anchor) =>
      lineTop(index, active) +
      anchorOffsetY(index, index == active, anchor.target) -
      anchor.resolve(viewSize.height);
  double contentHeight(int active) =>
      _starts.last +
      countdownExtent +
      _delta(active) -
      (metrics.isEmpty ? 0 : style.preset.layout.lineSpacing);

  /// First intersecting entry, using a binary search over normal line prefixes.
  int lineAtOffset(double offset, int active, {double bottomExtension = 0}) {
    var low = firstIndex;
    var high = firstIndex + metrics.length;
    while (low < high) {
      final mid = low + ((high - low) >> 1);
      if (lineTop(mid, active) +
              getLineHeight(mid == active, mid) +
              bottomExtension <
          offset) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low;
  }

  int closestToAnchor(double scrollY, int active, LyricAnchor anchor) {
    final point = scrollY + anchor.resolve(viewSize.height);
    var low = firstIndex;
    var high = firstIndex + metrics.length;
    double center(int i) =>
        lineTop(i, active) + anchorOffsetY(i, i == active, anchor.target);
    while (low < high) {
      final mid = low + ((high - low) >> 1);
      if (center(mid) < point) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    if (low == firstIndex) return low;
    if (low == firstIndex + metrics.length) return low - 1;
    return point - center(low - 1) <= center(low) - point ? low - 1 : low;
  }

  LyricLayout restyle(ResolvedPreset next, Size size) {
    if (!next.sameTextPaint(style)) {
      for (final line in metrics) {
        final useActive = fixed || line.activeOnly;
        line.updatePaintStyles(
            textStyle: useActive ? next.activeTextStyle : next.textStyle,
            activeStyle: next.activeTextStyle,
            translationStyle: useActive
                ? next.activeTranslationTextStyle
                : next.translationTextStyle,
            activeTranslationStyle: next.activeTranslationTextStyle);
      }
    }
    // Prefixes measure normal rows only. The active height delta and viewport
    // anchors are resolved on demand, including during a vertical resize.
    if (size.width == viewSize.width &&
        style.padding == next.padding &&
        style.preset.layout.lineSpacing == next.preset.layout.lineSpacing &&
        style.preset.layout.translationSpacing ==
            next.preset.layout.translationSpacing) {
      style = next;
      _viewSize = size;
      return this;
    }
    return LyricLayout._(metrics, next, size, firstIndex, _nextStarts);
  }

  void dispose() {
    for (final line in metrics) {
      line.dispose();
    }
  }
}
