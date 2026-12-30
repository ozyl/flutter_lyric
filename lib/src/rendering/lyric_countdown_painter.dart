import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import '../compat/painting.dart';
import '../preset/lyric_countdown.dart';
import 'lyric_cylinder.dart';
import 'resolved_preset.dart';

/// Playback and viewport geometry consumed only by the Canvas renderer.
class LyricCountdownFrame {
  final int nextIndex;
  final Duration gapStart;
  final Duration gapEnd;
  final Duration displayStart;
  final Duration position;
  final bool isIntro;
  final Rect rect;
  final double dotProgress;

  const LyricCountdownFrame({
    required this.nextIndex,
    required this.gapStart,
    required this.gapEnd,
    required this.displayStart,
    required this.position,
    required this.isIntro,
    required this.rect,
    required this.dotProgress,
  });

  Duration get remaining => gapEnd - position;
  double get progress => ((position - displayStart).inMicroseconds /
          (gapEnd - displayStart).inMicroseconds)
      .clamp(0.0, 1.0)
      .toDouble();
}

/// Draws countdown dots in the lyric viewport without building Widgets.
class LyricCountdownPainter {
  final ResolvedPreset style;
  final LyricCountdownFrame frame;
  final Rect? previewBounds;
  final LyricCylinder? cylinder;
  final Paint? fade;
  final bool animate;

  const LyricCountdownPainter(this.style, this.frame,
      {this.previewBounds, this.cylinder, this.fade, this.animate = true});

  // Clear the dimmed dots with the last one, even with a custom dot count.
  double get _exitOpacity {
    if (!animate || previewBounds == null) return 1;
    final config = style.preset.countdown;
    final fade =
        math.min(240000, config.dotDuration.inMicroseconds / config.dotCount);
    return math.min(1.0, frame.remaining.inMicroseconds / fade);
  }

  // Reuse one local gradient for every lit dot, without a blur layer.
  Paint _glow(Color lit, double reach) {
    final alpha = colorOpacity(lit);
    final colors = [
      colorWithOpacity(lit, .52 * alpha),
      colorWithOpacity(lit, .12 * alpha),
      colorWithOpacity(lit, 0),
    ];
    return Paint()
      ..shader =
          ui.Gradient.radial(Offset.zero, reach, colors, const [0, .5, 1]);
  }

  double get _width {
    final config = style.preset.countdown;
    return config.dotCount * config.dotSize +
        (config.dotCount - 1) * config.dotSpacing;
  }

  /// Fit the dots and the preview together. Release the extra space during
  /// the fade so the lyric reaches its normal position at the cue.
  Rect get previewExtent {
    final rect = frame.rect;
    final opacity = _exitOpacity;
    final width = math.min(rect.width, _width) * opacity;
    final top = rect.bottom + style.preset.countdown.spacing;
    final height = (top - rect.top) * opacity;
    return Rect.fromLTWH(rect.left + style.contentOffsetX(width, rect.width),
        top - height, width, height);
  }

  double _breath(LyricCountdown config) {
    final waiting = frame.remaining - config.dotDuration;
    if (!animate ||
        waiting <= Duration.zero ||
        config.breathDuration == Duration.zero) {
      return 0;
    }

    // Work back from each phase boundary so both pulses finish fully lit.
    // Ease into a partial first cycle when the gap starts mid-period.
    final gentle = waiting > config.breathDuration;
    final cycle = gentle ? 2400000 : 1600000;
    final remaining = gentle ? waiting - config.breathDuration : waiting;
    final phase = remaining.inMicroseconds % cycle;
    var elapsed = frame.position - frame.displayStart;
    if (!gentle && elapsed > config.breathDuration - waiting) {
      elapsed = config.breathDuration - waiting;
    }
    final distance =
        math.min(elapsed.inMicroseconds, math.min(phase, cycle - phase));
    final amplitude = gentle ? .4 : 1.0;
    return amplitude * (1 - math.cos(distance / cycle * math.pi * 2)) / 2;
  }

  void paint(Canvas canvas, Rect viewport, {Matrix4? projection}) {
    final rect = frame.rect;
    final reading = previewBounds;
    if (rect.isEmpty || (reading == null && !rect.overlaps(viewport))) return;
    final roll = cylinder;
    final strip = roll?.front(rect) ?? rect;
    if (roll != null) {
      projection = roll.projection(strip);
      if (projection == null) return;
    }
    final config = style.preset.countdown;
    final active = config.color ??
        style.activeTextStyle.color ??
        style.activeTextStyle.foreground?.color ??
        const Color(0xFFFFFFFF);
    final inactive = config.inactiveColor ??
        colorWithOpacity(active, colorOpacity(active) * .2);
    final breath = _breath(config);
    final lit =
        colorWithOpacity(active, colorOpacity(active) * (1 - .35 * breath));
    final width = _width;
    final scale = math.min(
        1.0, math.min(rect.width / width, rect.height / config.dotSize));
    final left = rect.left + style.contentOffsetX(width * scale, rect.width);
    final ltr = config.direction == LyricCountdownDirection.leftToRight ||
        (config.direction == LyricCountdownDirection.startToEnd &&
            style.direction == TextDirection.ltr);
    final opacity = _exitOpacity;
    final step = config.dotSize + config.dotSpacing;
    final radius = config.dotSize / 2 * scale * (1 - .14 * breath);
    final paint = Paint();
    final reach = radius * 4;
    final glow = style.preset.hasCamera ? _glow(lit, reach) : null;
    canvas.save();
    // Let the halo extend past a start/end alignment, but keep it clear of
    // playback controls above and below the lyrics.
    canvas.clipRect(reading == null
        ? viewport
        : Rect.fromLTRB(
            viewport.left, reading.top, viewport.right, reading.bottom));
    if (projection != null) canvas.transform(projection.storage);
    if (strip != rect) canvas.clipRect(strip);
    if (fade != null) canvas.saveLayer(rect, Paint());
    for (var i = 0; i < config.dotCount; i++) {
      final column = ltr ? i : config.dotCount - 1 - i;
      final dim = (frame.dotProgress * config.dotCount - i).clamp(0.0, 1.0);
      final color = Color.lerp(lit, inactive, dim)!;
      final center = Offset(
          left + (column * step + config.dotSize / 2) * scale, rect.center.dy);
      if (glow != null && dim < 1) {
        glow.color = colorWithOpacity(lit, opacity * (1 - dim));
        canvas.save();
        canvas.translate(center.dx, center.dy);
        canvas.drawRect(
            Rect.fromCircle(center: Offset.zero, radius: reach), glow);
        canvas.restore();
      }
      paint.color = opacity == 1
          ? color
          : colorWithOpacity(color, colorOpacity(color) * opacity);
      canvas.drawCircle(center, radius, paint);
    }
    if (fade != null) {
      canvas.translate(rect.left, rect.top);
      canvas.drawRect(Offset.zero & rect.size, fade!);
      canvas.restore();
    }
    canvas.restore();
  }
}
