import 'package:flutter/rendering.dart';

import '../preset/lyric_effects.dart';
import '../preset/lyric_preset.dart';
import 'lyric_countdown_painter.dart';
import 'lyric_layout.dart';
import 'lyric_word_layout.dart';
import 'lyric_word_raster.dart';

/// Geometry and paragraph ownership for one visible row in paint order.
/// The layout belongs to the source and is valid for the current paint pass.
class LyricPaintRow {
  final int index;
  final LyricLayout layout;
  final bool active;
  final LyricLineVisualState visual;
  final double top;
  final double sigma;
  final Rect bounds;

  const LyricPaintRow({
    required this.index,
    required this.layout,
    required this.active,
    required this.visual,
    required this.top,
    required this.sigma,
    required this.bounds,
  });
}

/// Word painters sample the row's clock, including frozen outgoing words.
abstract class LyricWordPaintSource {
  LyricPreset get preset;
  bool get characterFloatEnabled;
  Duration positionFor(int index);
  double scaleFor(int index);
  double wordPopLift(int line, LyricWordSegment segment);
  double characterFloatLift(int line, int character, {LyricWordLine? wordLine});
}

/// Read-only inputs for composing a lyric frame. The owner chooses the visible
/// rows and their transforms, and retains all layouts and caches across frames.
abstract class LyricPaintSource implements LyricWordPaintSource {
  LyricCountdownPainter? get countdownPainter;
  Iterable<LyricPaintRow> get paintRows;

  bool get reduceMotion;
  double get devicePixelRatio;
  LyricWordRasterCache get wordRasterCache;
}
