import 'dart:math' as math;
import 'package:flutter/rendering.dart';

/// Orthographic view of the front half of a horizontal cylinder. The layout
/// and scroll offset measure arc length, so a scroll of dy turns *all* rows
/// by dy / radius, including the gaps between variable-height paragraphs.
class LyricCylinder {
  final double axis;
  final double radius;
  late final double _start = axis - math.pi * radius / 2;
  late final double _end = axis + math.pi * radius / 2;

  LyricCylinder(this.axis, this.radius);

  double _unroll(double y) =>
      axis + radius * math.asin(((y - axis) / radius).clamp(-1.0, 1.0));

  /// Invert only the visible arc. A shallow curve can have a radius much
  /// larger than the viewport, even for a very short list.
  Rect unroll(Rect viewport) => Rect.fromLTRB(viewport.left,
      _unroll(viewport.top), viewport.right, _unroll(viewport.bottom));

  Rect front(Rect bounds) {
    if (bounds.top >= _start && bounds.bottom <= _end) return bounds;
    return Rect.fromLTRB(bounds.left, math.max(_start, bounds.top),
        bounds.right, math.min(_end, bounds.bottom));
  }

  double _project(double y) => axis + radius * math.sin((y - axis) / radius);

  /// Map both edges of a strip. Projecting just its center and rotating a
  /// tangent plane would let adjacent strips overlap near the silhouette.
  Matrix4? projection(Rect strip) {
    if (strip.isEmpty) return null;
    final top = _project(strip.top);
    final height = _project(strip.bottom) - top;
    // A strip turning edge-on can round to zero. Never invert that matrix.
    if (height < .0001) return null;
    final scale = height / strip.height;
    return Matrix4.diagonal3Values(1, scale, 1)
      ..setEntry(1, 3, top - scale * strip.top);
  }

  // Keep short lyrics on the single-matrix path. Even if one paragraph
  // covers the entire front of the cylinder, it takes at most 16 strips.
  late final double _stripHeight = math.pi / 16 * radius;

  bool needsStrips(Rect rect) =>
      rect.height > _stripHeight || rect.top <= _start || rect.bottom >= _end;

  /// The outer matrix already maps the two edges to the cylinder. Bend the
  /// interior of a tall paragraph within those bounds, so extra row rotations
  /// and hit testing still see a single continuous rectangle.
  void paintStrips(
      Canvas canvas, Rect rect, double overhang, VoidCallback paint) {
    final count = math.min(16, (rect.height / _stripHeight).ceil());
    final ink = front(rect.inflate(overhang));
    final start = _project(rect.top);
    final factor = rect.height / (_project(rect.bottom) - start);
    var top = rect.top;
    var mappedTop = top;
    for (var i = 1; i <= count; i++) {
      final bottom = rect.top + rect.height * i / count;
      final mappedBottom = rect.top + (_project(bottom) - start) * factor;
      canvas.save();
      canvas.translate(0, mappedTop);
      canvas.scale(1, (mappedBottom - mappedTop) / (bottom - top));
      canvas.translate(0, -top);
      // Only interior seams and the silhouette cut through the ink. Keep
      // glyph overhang, shadows and blur outside the paragraph's bounds.
      canvas.clipRect(
          Rect.fromLTRB(ink.left, i == 1 ? ink.top : top, ink.right,
              i == count ? ink.bottom : bottom),
          doAntiAlias: false);
      paint();
      canvas.restore();
      top = bottom;
      mappedTop = mappedBottom;
    }
  }
}
