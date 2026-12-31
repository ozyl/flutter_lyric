import 'dart:ui' as ui;
import 'package:flutter/painting.dart';
import '../compat/painting.dart';
import '../preset/lyric_effects.dart';
import 'lyric_layout.dart';
import 'line_metrics.dart';
import 'line_transition.dart';
import 'resolved_preset.dart';
import 'lyric_paint_source.dart';
import 'lyric_word_painter.dart';

/// Composes a frame in canvas order. Viewport owners supply the clipped,
/// transformed rows. A standalone layout can also be painted without a view.
class LyricPainter {
  final LyricLayout layout;
  final int playIndex;
  final double scrollY;
  final int? selectedIndex;
  final LyricPaintSource? _source;
  final _ParagraphPainter _text;
  int debugPaintedLines = 0;

  LyricPainter({
    required this.layout,
    required this.playIndex,
    required this.scrollY,
    double activeHighlightWidth = 0,
    LyricLineSwitchState switchState = const LyricLineSwitchState(),
    bool isSelecting = false,
    this.selectedIndex,
    LyricPaintSource? source,
  })  : _source = source,
        _text = _ParagraphPainter(
            layout, playIndex, activeHighlightWidth, switchState, isSelecting);

  // Standalone callers provide progress directly. In a view each painted
  // row samples its own time, so culled rows need no word measurements.
  double get activeHighlightWidth {
    final source = _source;
    if (source == null) return _text.activeHighlightWidth;
    if (!layout.contains(playIndex)) return 0;
    return layout.highlightWidth(
        playIndex, true, source.positionFor(playIndex));
  }

  void paint(Canvas canvas, Size size) {
    debugPaintedLines = 0;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final source = _source;
    if (source == null) {
      _paintLayout(canvas, size);
    } else {
      _paintFrame(canvas, source, size);
    }
    canvas.restore();
  }

  void _paintLayout(Canvas canvas, Size size) {
    final first = layout.lineAtOffset(scrollY, playIndex);
    canvas.translate(layout.style.padding.left, 0);
    final innerSize = Size(layout.contentWidth, size.height);
    for (var i = first; i < layout.firstIndex + layout.metrics.length; i++) {
      final y = layout.lineTop(i, playIndex) - scrollY;
      if (y >= size.height) break;
      debugPaintedLines++;
      canvas.save();
      canvas.translate(0, y);
      drawLine(canvas, layout.metric(i), innerSize, i, selectedIndex == i);
      canvas.restore();
    }
  }

  void _paintFrame(Canvas canvas, LyricPaintSource source, Size size) {
    final projection = source.listProjection;
    if (projection != null) canvas.transform(projection.storage);
    source.paintBackground(canvas, size);
    final countdown = source.countdownPainter;
    var paintedCountdown = false;
    final pivot = layout.style.contentOffsetX(0, layout.contentWidth);
    for (final row in source.paintRows) {
      if (!paintedCountdown &&
          countdown != null &&
          row.index >= countdown.frame.nextIndex) {
        countdown.paint(canvas, source.flatViewport,
            projection:
                countdown.previewBounds == null ? null : row.projection);
        paintedCountdown = true;
      }
      debugPaintedLines++;
      final transform = row.projection;
      canvas.save();
      if (transform != null) canvas.transform(transform.storage);
      final cylinder = row.cylinder;
      if (cylinder == null) {
        _paintRow(canvas, source, row, pivot);
      } else {
        cylinder.paintStrips(
            canvas,
            row.bounds,
            _overhang(row) * row.visual.scale,
            () => _paintRow(canvas, source, row, pivot));
      }
      canvas.restore();
    }
    if (!paintedCountdown) countdown?.paint(canvas, source.flatViewport);
  }

  void _paintRow(
      Canvas canvas, LyricPaintSource source, LyricPaintRow row, double pivot) {
    final visual = row.visual;
    final current = row.layout;
    final metric = current.metric(row.index);
    canvas.translate(current.style.padding.left + visual.offset.dx,
        row.top + visual.offset.dy);
    canvas.translate(pivot, 0);
    canvas.scale(visual.scale);
    canvas.translate(-pivot, 0);
    final fade = row.fade;
    final layered = visual.opacity < 1 || row.sigma > 0 || fade != null;
    final layerBounds = layered ? _saveRowLayer(canvas, row) : null;
    canvas.translate(0, current.headroom);
    _text.paint(canvas, metric, current.contentWidth, row.index,
        selectedIndex == row.index,
        row: row, source: source, isolated: layered && row.stableHighlight);
    if (fade != null) {
      canvas.translate(0, -current.headroom);
      canvas.drawRect(layerBounds!, fade);
    }
    if (layered) canvas.restore();
  }

  double _overhang(LyricPaintRow row) =>
      row.layout.metric(row.index).textPainter.preferredLineHeight +
      row.sigma * 3 +
      row.layout.headroom;

  Rect _saveRowLayer(Canvas canvas, LyricPaintRow row) {
    final current = row.layout;
    final bounds = Rect.fromLTWH(0, 0, current.contentWidth,
            current.getLineHeight(row.active, row.index))
        .inflate(_overhang(row));
    final paint = Paint()
      ..color = colorWithOpacity(const Color(0xFFFFFFFF), row.visual.opacity);
    if (row.sigma > 0) {
      paint.imageFilter =
          ui.ImageFilter.blur(sigmaX: row.sigma, sigmaY: row.sigma);
    }
    canvas.saveLayer(bounds, paint);
    return bounds;
  }

  void drawLine(Canvas canvas, LineMetrics metric, Size size, int index,
          bool isInAnchorArea, {bool isolated = false}) =>
      _text.paint(canvas, metric, size.width, index, isInAnchorArea,
          isolated: isolated);

  double contentOffsetX(double contentWidth, double containerWidth) =>
      layout.style.contentOffsetX(contentWidth, containerWidth);
}

/// Colors the main paragraph and translation after the compositor has placed
/// the row. Standalone switch animations and prepared rows share this path.
class _ParagraphPainter {
  final LyricLayout layout;
  final int playIndex;
  final double activeHighlightWidth;
  final LyricLineSwitchState switchState;
  final bool isSelecting;
  ResolvedPreset get style => layout.style;

  const _ParagraphPainter(this.layout, this.playIndex,
      this.activeHighlightWidth, this.switchState, this.isSelecting);

  static Color? _textColor(TextStyle style) =>
      style.color ?? style.foreground?.color;

  // Interpolating identical translucent colors can introduce rounding noise
  // and replace a cached paragraph during an otherwise scale-only change.
  static Color? _transitionColor(
      TextStyle normal, TextStyle active, double? activity) {
    if (activity == null) return null;
    final from = _textColor(normal);
    final to = _textColor(active);
    return from == to ? from : Color.lerp(from, to, activity);
  }

  void _applyColor(TextPainter painter, TextStyle source, Color color) {
    final span = painter.text! as TextSpan;
    final previous = _textColor(span.style!);
    if (previous == color) return;
    final foreground = source.foreground;
    TextStyle updated = source;
    if (foreground == null) {
      updated = source.copyWith(color: color);
    } else if (foreground.color != color) {
      final tinted = recolorForeground(foreground, color);
      // Paint stores colors at engine precision. Reuse the selected span
      // when its color only differs from the requested Color by rounding.
      if (previous == tinted.color) return;
      updated = source.copyWith(foreground: tinted);
    }
    painter.text = TextSpan(text: span.text, style: updated);
    // A new foreground Paint invalidates geometry. A color change keeps it.
    if (foreground != null) {
      painter.layout(maxWidth: layout.contentWidth);
    }
  }

  double _applyStandaloneScale(
    Canvas canvas,
    LineMetrics metric,
    int index,
    TextPainter painter,
  ) {
    if (!style.preset.motion.lineTransition.enabled) {
      return 0;
    }
    final transX = style.contentOffsetX(0, painter.width);
    if (index == switchState.enterIndex) {
      final enterAnimationValue = switchState.enterAnimationValue;
      final fromHeight = metric.height;
      final toHeight = metric.activeHeight;
      final transY = toHeight;
      canvas.translate(transX, transY);
      canvas.scale(
          1 - ((toHeight - fromHeight) / toHeight) * (1 - enterAnimationValue));
      canvas.translate(-transX, -transY);
    }
    if (index == switchState.exitIndex) {
      final exitAnimationValue = switchState.exitAnimationValue;
      final fromHeight = metric.activeHeight;
      final toHeight = metric.height;
      final transY = 0.0;
      canvas.translate(transX, transY);
      final scale =
          ((fromHeight - toHeight) / fromHeight) * (1 - exitAnimationValue);
      canvas.scale(1 + scale);
      canvas.translate(-transX, -transY);
      return toHeight * scale;
    }
    return 0;
  }

  Color _resolveColor(TextStyle baseStyle, Color selectColor, bool isSelecting,
      bool isInAnchorArea, Color? customColor) {
    if (isSelecting && isInAnchorArea) return selectColor;
    return customColor ??
        _textColor(baseStyle) ??
        (layout.fixed ? const Color(0xFFFFFFFF) : const Color(0xFF000000));
  }

  void paint(
    Canvas canvas,
    LineMetrics metric,
    double width,
    int index,
    bool isInAnchorArea, {
    LyricPaintRow? row,
    LyricPaintSource? source,
    bool isolated = false,
  }) {
    final isActive = row?.active ?? (playIndex == index);

    final painter = isActive ? metric.activeTextPainter : metric.textPainter;
    double? activity = row?.visual.activity;
    if (activity == null && style.preset.motion.lineTransition.enabled) {
      if (index == switchState.enterIndex) {
        activity = switchState.enterAnimationValue;
      } else if (index == switchState.exitIndex) {
        activity = 1.0 - switchState.exitAnimationValue;
      }
    }

    final highlightOpacity = activity ?? 1.0;
    final baseStyle = isActive ? style.activeTextStyle : style.textStyle;
    final targetColor = _resolveColor(
        baseStyle,
        style.selectedTextColor,
        isSelecting &&
            (!layout.fixed || style.preset.text.selectedTextColor != null),
        isInAnchorArea,
        _transitionColor(style.textStyle, style.activeTextStyle, activity));
    final effects = style.preset.motion.wordEffects;
    final hasHighlight = style.preset.effects.highlight.enabled;
    final canHighlight = hasHighlight &&
        highlightOpacity > 0 &&
        (row != null ||
            isActive ||
            (index == switchState.exitIndex &&
                style.preset.motion.lineTransition.enabled));
    // Camera previews already move before the first word is highlighted.
    // Keep their glyph sampling identical across the cue.
    final useWordPainter = row != null &&
        (highlightOpacity > 0 ||
            (row.projection != null &&
                style.preset.hasCamera &&
                effects.lift > 0 &&
                source != null &&
                !source.characterFloatEnabled)) &&
        row.layout.usesWordPainter(index);
    var highlightWidth = double.infinity;
    if (canHighlight &&
        !useWordPainter &&
        (row != null || isActive) &&
        metric.words?.isNotEmpty == true) {
      highlightWidth = row == null
          ? activeHighlightWidth
          : row.layout
              .highlightWidth(index, isActive, source!.positionFor(index));
    }
    final drawHighlighted = canHighlight && highlightWidth > 0;
    if (!drawHighlighted || useWordPainter) {
      _applyColor(painter, layout.fixed ? style.activeTextStyle : baseStyle,
          targetColor);
    }
    canvas.save();
    canvas.translate(style.contentOffsetX(painter.width, width), 0);
    final switchOffset = row == null
        ? _applyStandaloneScale(canvas, metric, index, painter)
        : 0.0;
    if (useWordPainter &&
        source != null &&
        (hasHighlight ||
            (effects.lift > 0 &&
                effects.liftDuration > Duration.zero &&
                !source.reduceMotion) ||
            source.characterFloatEnabled)) {
      final line = row.layout.wordLine(index, isActive);
      LyricWordPainter(source,
              baseColor: targetColor,
              rasterCache: source.wordRasterCache,
              pixelRatio: source.devicePixelRatio)
          .paint(canvas, line, index, highlightOpacity, ripple: row.ripple);
    } else if (drawHighlighted &&
        row?.stableHighlight == true &&
        highlightOpacity == 1 &&
        highlightWidth == double.infinity &&
        style.preset.effects.highlight.color != null &&
        baseStyle.foreground == null) {
      // Reuse a single colored paragraph across frames.
      _applyColor(painter, baseStyle,
          Color.alphaBlend(style.preset.effects.highlight.color!, targetColor));
      painter.paint(canvas, Offset.zero);
    } else if (drawHighlighted) {
      _drawHighlightedText(
        style.preset.effects.highlight,
        canvas,
        isActive ? metric.activeMaskPainter : metric.textMaskPainter,
        isActive ? metric.activeMetrics : metric.metrics,
        targetColor,
        highlightTotalWidth: highlightWidth,
        animationOpacity: highlightOpacity,
        isolated: isolated,
      );
    } else if (row != null && row.ripple > 0) {
      _paintRipple(canvas, painter, metric.activeMetrics, row.ripple);
    } else {
      painter.paint(canvas, Offset.zero);
    }
    // Keep the last painted color. Restoring the span here invalidates Flutter's
    // paragraph cache, even when the next frame uses exactly the same color.
    canvas.restore();
    if (metric.hasTranslation) {
      final mainHeight = isActive ? metric.activeHeight : metric.height;
      final tPainter = isActive
          ? metric.activeTranslationTextPainter
          : metric.translationTextPainter;
      final normal = style.translationTextStyle;
      final active = style.activeTranslationTextStyle;
      final tTargetColor = _resolveColor(
          isActive ? active : normal,
          style.selectedTranslationTextColor,
          isSelecting &&
              (!layout.fixed ||
                  style.preset.text.selectedTranslationTextColor != null),
          isInAnchorArea,
          _transitionColor(normal, active, activity));
      _applyColor(
          tPainter, isActive || layout.fixed ? active : normal, tTargetColor);
      canvas.save();
      canvas.translate(style.contentOffsetX(tPainter.width, width), 0);
      canvas.translate(0, switchOffset);
      tPainter.paint(
          canvas,
          Offset(
              0,
              mainHeight +
                  effects.floatAmplitude +
                  style.preset.layout.translationSpacing));
      canvas.restore();
    }
  }

  // Reuse the shaped paragraph. Shearing each visual line preserves kerning,
  // ligatures and the original wrap points throughout the entrance.
  void _paintRipple(Canvas canvas, TextPainter text, List<ui.LineMetrics> lines,
      double amount) {
    if (lines.isEmpty) return;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final top = line.baseline - line.ascent;
      canvas.save();
      applyLyricRipple(canvas, text.width, lines, i, amount);
      if (lines.length > 1) {
        final margin = line.height;
        canvas.clipRect(Rect.fromLTRB(
            -margin,
            i == 0 ? -margin : top,
            text.width + margin,
            i == lines.length - 1 ? text.height + margin : top + line.height));
      }
      text.paint(canvas, Offset.zero);
      canvas.restore();
    }
  }
}

void _drawHighlightColors(
  LyricHighlight highlight,
  Canvas canvas,
  List<ui.LineMetrics> metrics,
  Rect bounds, {
  required TextDirection textDirection,
  double highlightTotalWidth = 0,
  double animationOpacity = 1.0,
  Color? baseColor,
}) {
  if (highlightTotalWidth < 0 || animationOpacity <= 0) return;
  final activeHighlightColor = highlight.color;
  final activeHighlightGradient = highlight.gradient;
  if (activeHighlightColor == null && activeHighlightGradient == null) {
    return;
  }

  final highlightFullMode = highlightTotalWidth == double.infinity;
  var accWidth = 0.0;

  final grad = activeHighlightGradient ??
      LinearGradient(colors: [activeHighlightColor!, activeHighlightColor]);

  final gradient = animationOpacity < 1.0
      ? LinearGradient(
          colors: grad.colors
              .map((c) => colorWithOpacity(
                  c, (colorOpacity(c) * animationOpacity).clamp(0.0, 1.0)))
              .toList(),
          stops: grad.stops,
          begin: grad.begin,
          end: grad.end,
          tileMode: grad.tileMode,
          transform: grad.transform,
        )
      : grad;
  final extraFadeWidth = highlight.tailFadeWidth;
  // The fade meets the right edge of the painted prefix. A directional
  // gradient in RTL can put its first color at that edge.
  late final edgeColor = gradient.begin.resolve(textDirection).x >
          gradient.end.resolve(textDirection).x
      ? gradient.colors.first
      : gradient.colors.last;
  late final fade =
      LinearGradient(colors: [edgeColor, colorWithOpacity(edgeColor, 0)]);

  const pad = 2;
  // These rectangles only supply colors; the text mask supplies all glyph
  // antialiasing. AA on adjoining solid/fade rectangles would leave a seam.
  final paint = Paint()
    ..isAntiAlias = false
    ..blendMode = baseColor == null ? BlendMode.srcOver : BlendMode.srcIn
    ..colorFilter = baseColor == null
        ? null
        : ColorFilter.mode(baseColor, BlendMode.dstOver);
  // dstOver places the constant base behind each shader sample *before*
  // srcIn applies neutral glyph coverage. This preserves arbitrary alpha
  // without another offscreen color group. Each pixel must be colored once;
  // fill only the gaps and the unhighlighted suffixes with the base below.
  final basePaint = Paint()
    ..isAntiAlias = false
    ..color = baseColor ?? const Color(0x00000000)
    ..blendMode = BlendMode.srcIn;
  var remainingTop = bounds.top;
  var remainingLeft = bounds.left;
  void drawBase(Rect rect) {
    if (baseColor != null && !rect.isEmpty) canvas.drawRect(rect, basePaint);
  }

  void drawSegment(Rect rect, ui.Shader shader) {
    paint.shader = shader;
    canvas.drawRect(rect, paint);
    remainingLeft = rect.right;
  }

  for (var line in metrics) {
    final top = line.baseline - line.ascent;
    final height = line.ascent + line.descent;
    // Extend the outside edges beyond the glyph coverage. Keep wrapped rows
    // adjacent so their color fields cannot overlap each other.
    final paintTop = line == metrics.first ? bounds.top : top;
    final paintBottom = line == metrics.last ? bounds.bottom : top + height;
    final fadeEnd = highlightTotalWidth - accWidth;
    if (!highlightFullMode && fadeEnd <= 0) break;
    drawBase(Rect.fromLTRB(bounds.left, remainingTop, bounds.right, paintTop));
    remainingTop = paintBottom;
    remainingLeft = bounds.left;
    if (highlightFullMode) {
      final rect = Rect.fromLTWH(
        line.left - pad,
        line.baseline - line.ascent,
        line.width + pad,
        line.ascent + line.descent,
      );
      drawSegment(
        Rect.fromLTRB(bounds.left, paintTop, bounds.right, paintBottom),
        gradient.createShader(rect, textDirection: textDirection),
      );
      accWidth += line.width;
      continue;
    }

    final fadeWidth = extraFadeWidth > 0 ? extraFadeWidth : 0.0;
    final fadeStart = fadeEnd - fadeWidth;
    final solidEnd = fadeWidth > 0 ? fadeStart : fadeEnd;

    if (solidEnd > 0) {
      final solidRect = Rect.fromLTRB(
        line.left - pad,
        top,
        line.left + solidEnd.clamp(0.0, line.width),
        top + height,
      );
      drawSegment(
        Rect.fromLTRB(
          bounds.left,
          paintTop,
          solidEnd >= line.width ? bounds.right : solidRect.right,
          paintBottom,
        ),
        gradient.createShader(solidRect, textDirection: textDirection),
      );
    }

    if (fadeWidth > 0 && fadeStart < line.width) {
      final fadeRect = Rect.fromLTRB(
        line.left + fadeStart,
        top,
        line.left + fadeEnd,
        top + height,
      );
      drawSegment(
        Rect.fromLTRB(
          fadeStart <= 0 ? bounds.left : fadeRect.left,
          paintTop,
          fadeEnd >= line.width ? bounds.right : fadeRect.right,
          paintBottom,
        ),
        fade.createShader(fadeRect),
      );
    }

    drawBase(Rect.fromLTRB(remainingLeft, paintTop, bounds.right, paintBottom));

    accWidth += line.width;

    if (highlightTotalWidth <= accWidth) break;
  }
  drawBase(
      Rect.fromLTRB(bounds.left, remainingTop, bounds.right, bounds.bottom));
}

void _drawHighlightedText(
  LyricHighlight highlight,
  Canvas canvas,
  TextPainter maskPainter,
  List<ui.LineMetrics> metrics,
  Color baseColor, {
  required double highlightTotalWidth,
  required double animationOpacity,
  required bool isolated,
}) {
  // Rasterize the glyph coverage once. Compose base/highlight colors before
  // applying that coverage, otherwise srcOver blends the AA edge twice and
  // leaves a base-colored fringe. An opaque mask also keeps highlight alpha
  // independent of the active text alpha (issue #41).
  // Bound the offscreen surfaces to this paragraph, allowing for glyph
  // overhang and antialiasing beyond the typographic line metrics.
  final bounds =
      (Offset.zero & maskPainter.size).inflate(maskPainter.preferredLineHeight);
  // Reuse an existing isolation layer before painting the translation.
  if (!isolated) canvas.saveLayer(bounds, Paint());
  maskPainter.paint(canvas, Offset.zero);
  // Unusual line metrics can overlap vertically. Keep group composition in
  // that case because independently replacing overlapping color fields would
  // apply coverage twice. Compare the same edges used by drawSegment.
  var nonOverlapping = true;
  for (var i = 1; i < metrics.length; i++) {
    final previous = metrics[i - 1];
    if (metrics[i].baseline - metrics[i].ascent <
        previous.baseline -
            previous.ascent +
            (previous.ascent + previous.descent)) {
      nonOverlapping = false;
      break;
    }
  }
  if (nonOverlapping) {
    _drawHighlightColors(highlight, canvas, metrics, bounds,
        textDirection: maskPainter.textDirection!,
        highlightTotalWidth: highlightTotalWidth,
        animationOpacity: animationOpacity,
        baseColor: baseColor);
    if (!isolated) canvas.restore();
    return;
  }
  canvas.saveLayer(bounds, Paint()..blendMode = BlendMode.srcIn);
  canvas.drawRect(bounds, Paint()..color = baseColor);
  _drawHighlightColors(highlight, canvas, metrics, bounds,
      textDirection: maskPainter.textDirection!,
      highlightTotalWidth: highlightTotalWidth,
      animationOpacity: animationOpacity);
  canvas.restore();
  if (!isolated) canvas.restore();
}
