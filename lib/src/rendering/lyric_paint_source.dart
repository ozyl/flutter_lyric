import 'package:flutter/rendering.dart';

import '../preset/lyric_effects.dart';
import '../preset/lyric_preset.dart';
import 'lyric_countdown_painter.dart';
import 'lyric_cylinder.dart';
import 'lyric_layout.dart';
import 'lyric_word_layout.dart';
import 'lyric_word_raster.dart';

/// Geometry and paragraph ownership for one visible row in paint order.
/// [bounds] is in the viewport's flat coordinate space before [projection].
/// The layout belongs to the source and is valid for the current paint pass.
class LyricPaintRow {
  final int index;
  final LyricLayout layout;
  final bool active;
  final LyricLineVisualState visual;
  final double top;
  final double sigma;
  final double ripple;
  final Rect bounds;

  /// Clip a partially hidden row or subdivide a tall one at the cylinder.
  final LyricCylinder? cylinder;
  final Matrix4? projection;

  /// Local alpha mask, shared with the rest of the settled row geometry.
  final Paint? fade;

  /// Full-line solid highlights can use the cached paragraph directly when
  /// the highlight strength stays constant for the lifetime of this row.
  final bool stableHighlight;

  const LyricPaintRow({
    required this.index,
    required this.layout,
    required this.active,
    required this.visual,
    required this.top,
    required this.sigma,
    this.ripple = 0,
    required this.bounds,
    this.cylinder,
    this.projection,
    this.fade,
    this.stableHighlight = false,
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
  Matrix4? get listProjection;
  Rect get flatViewport;
  LyricCountdownPainter? get countdownPainter;
  Iterable<LyricPaintRow> get paintRows;
  void paintBackground(Canvas canvas, Size size);

  bool get reduceMotion;
  double get devicePixelRatio;
  LyricWordRasterCache get wordRasterCache;
}
