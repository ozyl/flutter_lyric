// @dart=3.8

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'demo_presets.dart';

/// Paint within Slider's own track bounds so the thumb, pointer, keyboard
/// and Mist beam all use the same position, including during a drag.
class PlayerTrack extends SliderTrackShape with BaseSliderTrackShape {
  const PlayerTrack(this.style, this.gradient);

  final ProgressTrack style;
  final LinearGradient? gradient;

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
  }) {
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    if (rect.isEmpty) return;
    final canvas = context.canvas;
    final paint = Paint()..color = sliderTheme.inactiveTrackColor!;
    final shape = Path();
    if (style == ProgressTrack.fine || style == ProgressTrack.smooth) {
      shape.addRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2)),
      );
    } else {
      final count = math.max(
        1,
        (rect.width / (style == ProgressTrack.blocks ? 7 : 4)).round(),
      );
      final step = rect.width / count;
      for (var i = 0; i < count; i++) {
        final (width, height) = switch (style) {
          ProgressTrack.dial => (1.5, i % 5 == 0 ? 13.0 : 6.0),
          ProgressTrack.pulse => (
            2.4,
            4 + 14 * (math.sin(i * .37) * math.cos(i * .19)).abs(),
          ),
          _ => (step * .72, 6.0),
        };
        shape.addRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(rect.left + (i + .5) * step, rect.center.dy),
              width: width,
              height: height,
            ),
            Radius.circular(style == ProgressTrack.blocks ? .6 : width / 2),
          ),
        );
      }
    }
    canvas.drawPath(shape, paint);
    if (!isEnabled) return;
    final rtl = textDirection == TextDirection.rtl;
    final start = rtl ? rect.right : rect.left;
    final active = Rect.fromLTRB(
      math.min(start, thumbCenter.dx),
      rect.center.dy - 10,
      math.max(start, thumbCenter.dx),
      rect.center.dy + 10,
    );
    if (active.isEmpty) return;
    canvas.save();
    canvas.clipRect(active);
    paint
      ..color = sliderTheme.activeTrackColor!
      ..shader = gradient?.createShader(active, textDirection: textDirection);
    canvas.drawPath(shape, paint);
    canvas.restore();
  }
}
