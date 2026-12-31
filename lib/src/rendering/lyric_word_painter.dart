import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/painting.dart';
import 'package:flutter/rendering.dart' show Matrix4;
import '../compat/painting.dart';
import '../preset/lyric_effects.dart';
import 'lyric_paint_source.dart';
import 'lyric_word_layout.dart';
import 'lyric_word_raster.dart';

/// Apply the same entrance tilt to a whole row or its floating glyphs.
void applyLyricRipple(Canvas canvas, double width, List<ui.LineMetrics> lines,
    int index, double amount) {
  final slope = math.min(.06, lines.first.height * .25 / math.max(1, width));
  final side = lines.length == 1 ? 0.0 : 1 - 2 * index / (lines.length - 1);
  final shear = amount * side * slope;
  final dy = amount * lines[index].height * (.09 - .15 * side.abs());
  canvas.translate(0, dy - width * shear / 2);
  canvas.skew(0, shear);
}

class LyricWordPainter {
  final LyricWordPaintSource source;
  final Color? baseColor;
  final LyricWordRasterCache? rasterCache;
  final double pixelRatio;
  LyricWordPainter(this.source,
      {this.baseColor, this.rasterCache, this.pixelRatio = 1});

  Color _baseColor(LyricWordLine line) =>
      baseColor ??
      line.style.text.foreground?.color ??
      line.style.text.color ??
      const Color(0xFF000000);

  void paint(Canvas canvas, LyricWordLine line, int index, double activity,
      {double ripple = 0}) {
    if (source.characterFloatEnabled) {
      _floatingMain(canvas, line, index, activity,
          _gradientPaint(line, activity), ripple);
      return;
    }
    if (activity > 0 && line.segments.isEmpty) {
      if (!source.preset.effects.highlight.enabled) {
        line.text.paint(canvas, Offset.zero);
        return;
      }
      _coloredMask(
          canvas, line, null, 1, activity, _gradientPaint(line, activity));
      return;
    }
    final preset = source.preset;
    if (preset.motion.wordEffects.lift > 0 &&
        line.rows.length > 1 &&
        (preset.hasCamera || line.hasOverlappingRows)) {
      final spaced = line.spaced;
      if (spaced.rows.length == line.rows.length) {
        for (var row = 0; row < line.rows.length; row++) {
          final dy = line.paintBaseline(row) - spaced.paintBaseline(row);
          canvas.save();
          canvas.translate(0, dy);
          // Keep the original gradient field while moving the padded row
          // back to its screen baseline.
          _paintSegments(canvas, spaced, index, activity,
              _gradientPaint(line, activity, offsetY: -dy),
              row: row);
          canvas.restore();
        }
        return;
      }
    }
    _paintSegments(
        canvas, line, index, activity, _gradientPaint(line, activity));
  }

  void _paintSegments(Canvas canvas, LyricWordLine line, int index,
      double activity, Paint? gradient,
      {int? row}) {
    final preset = source.preset;
    var raster = preset.hasCamera && preset.motion.wordEffects.lift > 0
        ? rasterCache?.get(line, pixelRatio, paragraphMask: true)
        : null;
    bool paintMask({Color? tint}) {
      final mask = raster;
      if (mask == null) return false;
      try {
        mask.paintMask(canvas, 0, tint: tint);
        return true;
      } on Exception {
        rasterCache!.reject(line);
        raster = null;
        return false;
      }
    }

    final rowBounds = row == null ? null : line.rowBounds(row);
    canvas.save();
    if (rowBounds != null) canvas.clipRect(rowBounds, doAntiAlias: false);
    if (activity <= 0) {
      // A preview needs only the resting row, with no word layers or lift.
      if (!paintMask(tint: _baseColor(line))) {
        line.text.paint(canvas, Offset.zero);
      }
      canvas.restore();
      return;
    }
    // Unmatched text, spaces and glyph overhang remain at their original
    // position. Timed spans are removed before painting their lifted copies.
    canvas.clipPath(line.wordCutouts, doAntiAlias: false);
    line.text.paint(canvas, Offset.zero);
    canvas.restore();
    final segments = row == null ? line.segments : line.segmentsByRow[row];
    final position = source.positionFor(index);
    final flat = !preset.hasCamera && !preset.hasPerspective;
    final solid = flat && gradient == null;
    for (var i = 0; i < segments.length; i++) {
      final segment = segments[i];
      if (segment.clips.isEmpty) continue;
      final progress = segment.progress(position);
      final lift = source.wordPopLift(index, segment);
      var bounds = segment.bounds;
      // Adjacent pieces of the same shaped paragraph can share one mask
      // once they have the same solid color and vertical displacement.
      // Keep soft edges, gaps, wrapped words and moving pieces independent.
      if (solid && segment.canJoin && (progress == 0 || progress == 1)) {
        while (i + 1 < segments.length) {
          final next = segments[i + 1];
          if (!next.canJoin) break;
          final rect = next.clips.single;
          if (rect.top != bounds.top ||
              rect.bottom != bounds.bottom ||
              (rect.left != bounds.right && rect.right != bounds.left) ||
              next.progress(position) != progress ||
              source.wordPopLift(index, next) != lift) {
            break;
          }
          bounds = bounds.expandToInclude(rect);
          i++;
        }
      }
      canvas.save();
      canvas.translate(0, -lift);
      if (rowBounds != null && segment.clips.length > 1) {
        bounds = bounds.intersect(rowBounds);
        canvas.clipRect(bounds, doAntiAlias: false);
      }
      if (flat && segment.clips.length == 1) {
        canvas.clipRect(bounds, doAntiAlias: false);
      } else {
        canvas.clipPath(segment.clipPath, doAntiAlias: false);
      }
      canvas.saveLayer(bounds, Paint());
      _coloredMask(canvas, line, segment, progress, activity, gradient,
          bounds: bounds, isolated: true, maskPainted: paintMask());
      canvas.restore();
      canvas.restore();
    }
  }

  // Word clips include extra room for overhang. Only the unpadded paragraph
  // defines the color field, regardless of timing, wrapping or lift.
  Paint? _gradientPaint(LyricWordLine line, double activity,
      {double offsetY = 0}) {
    final gradient = source.preset.effects.highlight.gradient;
    if (activity <= 0 || gradient == null || line.text.size.isEmpty) {
      return null;
    }
    final active = activity == 1
        ? gradient
        : LinearGradient(
            colors: gradient.colors
                .map((c) => colorWithOpacity(c, colorOpacity(c) * activity))
                .toList(),
            stops: gradient.stops,
            begin: gradient.begin,
            end: gradient.end,
            tileMode: gradient.tileMode,
            transform: gradient.transform,
          );
    return Paint()
      ..isAntiAlias = false
      ..shader = active.createShader(Offset(0, offsetY) & line.text.size,
          textDirection: line.style.direction);
  }

  void _floatingMain(Canvas canvas, LyricWordLine line, int index,
      double activity, Paint? gradient, double ripple) {
    final characters = line.characters;
    final untimedLine = line.segments.isEmpty;
    final position = source.positionFor(index);
    final highlight = source.preset.effects.highlight;
    final base = _baseColor(line);
    final active = highlight.color == null
        ? base
        : Color.alphaBlend(
            colorWithOpacity(
                highlight.color!, colorOpacity(highlight.color!) * activity),
            base);
    // Mist floats the whole lyric, even when there is no highlight. Cache
    // the original ink (including color emoji) instead of recoloring a mask.
    final plainMist = !highlight.enabled &&
        source.preset.motion.lineTransition is MistTransition &&
        line.style.text.foreground == null &&
        line.style.text.color == base;
    var raster = plainMist || (highlight.enabled && highlight.gradient == null)
        ? rasterCache?.get(line, pixelRatio,
            originalColors: plainMist,
            transition: source.preset.motion.lineTransition)
        : null;
    // Even a tightly clipped paragraph may cause the engine to rasterize
    // new glyphs at each transition scale. At full size keep native text for
    // the highlight boundary, where it has the exact screen pixel phase.
    var reuseCoverage = false;
    if (raster != null && source.scaleFor(index) < 1) {
      try {
        reuseCoverage = raster.paintRemainder(canvas, line);
      } on Exception {
        rasterCache!.reject(line);
        raster = null;
      }
    }
    if (!reuseCoverage) {
      canvas.save();
      canvas.clipPath(line.characterCutouts, doAntiAlias: false);
      line.text.paint(canvas, Offset.zero);
      canvas.restore();
    }
    final basePaint = Paint()
      ..isAntiAlias = false
      ..filterQuality = FilterQuality.low
      ..colorFilter = ColorFilter.mode(base, BlendMode.srcIn);
    final activePaint = Paint()
      ..isAntiAlias = false
      ..filterQuality = FilterQuality.low
      ..colorFilter = ColorFilter.mode(active, BlendMode.srcIn);
    int? tiltedRow;
    for (final character in characters) {
      if (character.clips.isEmpty) continue;
      if (ripple > 0 && line.rows.isNotEmpty) {
        final row = line.rowForClip(character.clips.first);
        if (row != tiltedRow) {
          if (tiltedRow != null) canvas.restore();
          canvas.save();
          applyLyricRipple(canvas, line.text.width, line.rows, row, ripple);
          tiltedRow = row;
        }
      }
      final segment = character.segment;
      final pop = segment == null ? 0.0 : source.wordPopLift(index, segment);
      final lift = pop +
          source.characterFloatLift(index, character.ordinal, wordLine: line);
      if (raster != null && (plainMist || untimedLine || segment != null)) {
        final uniform = plainMist
            ? false
            : _uniformHighlight(character, segment?.progress(position) ?? 1,
                highlight.tailFadeWidth);
        if (uniform != null) {
          try {
            raster.paintCharacter(canvas, character.ordinal, lift,
                plainMist ? null : (uniform ? activePaint : basePaint));
            continue;
          } on Exception {
            // Deferred image rasterization can fail when first drawn. Keep the
            // existing renderer available, without retrying this atlas each frame.
            rasterCache!.reject(line);
            raster = null;
          }
        }
      }
      final bounds = character.bounds;
      // Translating drawParagraph itself snaps vertical glyph positions on
      // some engines. Move the rendered slice with bilinear sampling instead,
      // so even a subpixel breath stays continuous rather than stepping by 1px.
      canvas.saveLayer(
          bounds.expandToInclude(bounds.translate(0, -lift)).inflate(1),
          Paint()
            ..imageFilter = ui.ImageFilter.matrix(
                Matrix4.translationValues(0, -lift, 0).storage,
                filterQuality: FilterQuality.low));
      canvas.save();
      character.clip(canvas);
      if (!highlight.enabled || (!untimedLine && segment == null)) {
        line.text.paint(canvas, Offset.zero);
      } else {
        // Highlight retains the timed word's geometry/progress, even when that
        // word contains several independently floating characters.
        // The translation layer already isolates coverage; reuse it for the
        // color mask instead of allocating another surface for every glyph.
        if (reuseCoverage && raster != null) {
          try {
            raster.paintMask(canvas, character.ordinal);
          } on Exception {
            rasterCache!.reject(line);
            raster = null;
          }
        }
        _coloredMask(canvas, line, segment, segment?.progress(position) ?? 1,
            activity, gradient,
            isolated: true, maskPainted: reuseCoverage && raster != null);
      }
      canvas.restore();
      canvas.restore();
    }
    if (tiltedRow != null) canvas.restore();
  }

  // null means a highlight boundary crosses this slice. Such glyphs keep the
  // original composition, including the exact soft tail and bidi box order.
  bool? _uniformHighlight(
      LyricWordCharacter character, double progress, double tail) {
    if (progress <= 0) return false;
    final segment = character.segment;
    if (segment == null || progress >= 1) return true;
    var remaining = progress * (segment.highlightWidth + tail);
    bool? result;
    var matched = 0;
    for (var i = 0; i < segment.boxes.length; i++) {
      final box = segment.boxes[i];
      final wordClip = segment.clips[i];
      final width = box.right - box.left;
      for (final clip in character.clips) {
        if (!wordClip.overlaps(clip)) continue;
        // Include overhang in the test. The color field extends to a word's
        // outside edge only once its corresponding box is fully highlighted.
        final rtl = box.direction == TextDirection.rtl;
        final first = rtl ? box.right - clip.right : clip.left - box.left;
        final last = rtl ? box.right - clip.left : clip.right - box.left;
        final bool value;
        if (remaining <= 0 || first >= remaining) {
          value = false;
        } else if (remaining - tail >= width || last <= remaining - tail) {
          value = true;
        } else {
          return null;
        }
        if (result != null && result != value) return null;
        result = value;
        matched++;
      }
      remaining -= width;
    }
    return matched == character.clips.length ? result : null;
  }

  void _coloredMask(
      Canvas canvas,
      LyricWordLine line,
      LyricWordSegment? segment,
      double progress,
      double activity,
      Paint? gradient,
      {Rect? bounds,
      bool isolated = false,
      bool maskPainted = false}) {
    final base = _baseColor(line);
    bounds ??= segment == null || segment.boxes.isEmpty
        ? line.paintBounds
        : segment.bounds;
    if (!isolated) canvas.saveLayer(bounds, Paint());
    if (!maskPainted) line.mask.paint(canvas, Offset.zero);
    if (gradient == null) {
      _solidColors(canvas, segment, bounds, base, progress, activity);
      if (!isolated) canvas.restore();
      return;
    }
    // Compose base and highlight BEFORE applying glyph coverage. This avoids
    // double-antialiased edges and keeps highlight alpha independent of base.
    canvas.saveLayer(bounds, Paint()..blendMode = BlendMode.srcIn);
    canvas.drawRect(
        bounds,
        Paint()
          ..isAntiAlias = false
          ..color = base);
    if (progress > 0) {
      if (segment == null || progress >= 1) {
        canvas.drawRect(bounds, gradient);
      } else {
        final tail = source.preset.effects.highlight.tailFadeWidth;
        var remaining = progress * (segment.highlightWidth + tail);
        for (var i = 0; i < segment.boxes.length; i++) {
          final box = segment.boxes[i];
          final rect = box.toRect();
          final clip = segment.clips[i];
          final width = rect.width;
          final solid = (remaining - tail).clamp(0.0, width);
          final extent = remaining.clamp(0.0, width);
          final rtl = box.direction == TextDirection.rtl;
          if (solid > 0) {
            canvas.drawRect(
                Rect.fromLTRB(
                    rtl
                        ? (solid >= width ? clip.left : rect.right - solid)
                        : clip.left,
                    clip.top,
                    rtl
                        ? clip.right
                        : (solid >= width ? clip.right : rect.left + solid),
                    clip.bottom),
                gradient);
          }
          if (tail > 0 && extent > solid) {
            final start = remaining - tail;
            final end = remaining;
            final fadeRect = Rect.fromLTRB(
                rtl ? rect.right - end : rect.left + start,
                clip.top,
                rtl ? rect.right - start : rect.left + end,
                clip.bottom);
            canvas.saveLayer(clip, Paint());
            canvas.drawRect(
                Rect.fromLTRB(
                    rtl
                        ? (extent >= width ? clip.left : rect.right - extent)
                        : (solid <= 0 ? clip.left : rect.left + solid),
                    clip.top,
                    rtl
                        ? (solid <= 0 ? clip.right : rect.right - solid)
                        : (extent >= width ? clip.right : rect.left + extent),
                    clip.bottom),
                gradient);
            canvas.drawRect(
                clip,
                Paint()
                  ..isAntiAlias = false
                  ..blendMode = BlendMode.dstIn
                  ..shader = LinearGradient(
                    begin: rtl ? Alignment.centerRight : Alignment.centerLeft,
                    end: rtl ? Alignment.centerLeft : Alignment.centerRight,
                    colors: const [Color(0xFFFFFFFF), Color(0x00FFFFFF)],
                  ).createShader(fadeRect));
            canvas.restore();
          }
          remaining -= width;
        }
      }
    }
    canvas.restore();
    if (!isolated) canvas.restore();
  }

  // Each pixel replaces neutral coverage exactly once. Composing the base
  // behind the fade shader before srcIn preserves translucent colors without
  // a second color group or a third layer for the trailing fade.
  void _solidColors(Canvas canvas, LyricWordSegment? segment, Rect bounds,
      Color base, double progress, double activity) {
    final highlight = source.preset.effects.highlight;
    final color = highlight.color;
    final basePaint = Paint()
      ..isAntiAlias = false
      ..blendMode = BlendMode.srcIn
      ..color = base;
    if (color == null || progress <= 0 || activity <= 0) {
      canvas.drawRect(bounds, basePaint);
      return;
    }
    final active = colorWithOpacity(color, colorOpacity(color) * activity);
    final solidPaint = Paint()
      ..isAntiAlias = false
      ..blendMode = BlendMode.srcIn
      ..color = Color.alphaBlend(active, base);
    if (segment == null || progress >= 1) {
      canvas.drawRect(bounds, solidPaint);
      return;
    }
    final tail = highlight.tailFadeWidth;
    var remaining = progress * (segment.highlightWidth + tail);
    for (var i = 0; i < segment.boxes.length; i++) {
      final box = segment.boxes[i];
      final clip = segment.clips[i];
      final rtl = box.direction == TextDirection.rtl;
      final width = box.right - box.left;
      // Coordinates increase in reading order; extend the outer edges so
      // glyph overhang is colored as well as the typographic bounds.
      final start = rtl ? box.right - clip.right : clip.left - box.left;
      final end = rtl ? box.right - clip.left : clip.right - box.left;
      Rect rect(double a, double b) => Rect.fromLTRB(
          rtl ? box.right - b : box.left + a,
          clip.top,
          rtl ? box.right - a : box.left + b,
          clip.bottom);
      final solid = (remaining - tail).clamp(0.0, width);
      final extent = remaining.clamp(0.0, width);
      final solidEnd = solid <= 0 ? start : (solid >= width ? end : solid);
      final fadeEnd = extent <= 0 ? start : (extent >= width ? end : extent);
      if (solidEnd > start) {
        canvas.drawRect(rect(start, solidEnd), solidPaint);
      }
      if (tail > 0 && fadeEnd > solidEnd) {
        canvas.drawRect(
            rect(solidEnd, fadeEnd),
            Paint()
              ..isAntiAlias = false
              ..blendMode = BlendMode.srcIn
              ..colorFilter = ColorFilter.mode(base, BlendMode.dstOver)
              ..shader = LinearGradient(
                begin: rtl ? Alignment.centerRight : Alignment.centerLeft,
                end: rtl ? Alignment.centerLeft : Alignment.centerRight,
                colors: [active, colorWithOpacity(active, 0)],
              ).createShader(rect(remaining - tail, remaining)));
      }
      if (fadeEnd < end) canvas.drawRect(rect(fadeEnd, end), basePaint);
      remaining -= width;
    }
  }
}
