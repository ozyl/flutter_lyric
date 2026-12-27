import 'dart:math' as math;
import 'package:flutter/rendering.dart';
import '../preset/lyric_effects.dart';
import 'lyric_layout.dart';
import 'lyric_paint_source.dart';
import 'resolved_preset.dart';

/// Shared bounds for painting, selection overlays and hit testing.
class LyricGeometry {
  final ResolvedPreset style;
  final Size size;
  LyricGeometry(this.style, this.size);

  double get activeAnchorY => style.preset.activeAnchor.resolve(size.height);
  late final double _pivot = style.padding.left +
      style.contentOffsetX(
          0, math.max(0, size.width - style.padding.horizontal));

  Rect baseRect(LyricLayout layout, int index, bool active, double top) =>
      Rect.fromLTWH(style.padding.left, top, layout.contentWidth,
          layout.getLineHeight(active, index));

  LyricPaintRow? row(int index, LyricLayout layout,
      {required bool active,
      required double top,
      required LyricLineVisualState state,
      double sigma = 0,
      bool cull = false,
      bool content = false}) {
    var rect = baseRect(layout, index, active, top);
    if (!content && style.preset.layoutMode == LyricLayoutMode.dualStyle) {
      rect = Rect.fromLTWH(0, rect.top, size.width, rect.height);
    }
    final bounds = Rect.fromLTWH(
        _pivot * (1 - state.scale) + rect.left * state.scale + state.offset.dx,
        rect.top + state.offset.dy,
        rect.width * state.scale,
        rect.height * state.scale);
    if (cull) {
      final padding =
          (sigma * 3 + style.preset.wordEffects.extent) * state.scale;
      final padded = padding == 0 ? bounds : bounds.inflate(padding);
      if (!padded.overlaps(Offset.zero & size)) return null;
    }
    return LyricPaintRow(
        index: index,
        layout: layout,
        active: active,
        top: top,
        visual: state,
        sigma: sigma,
        bounds: bounds);
  }

  int? hitTest(Offset position, Iterable<LyricPaintRow> rows) {
    // The last row painted covers any earlier overlapping rows.
    int? hit;
    for (final row in rows) {
      if (row.bounds.contains(position)) hit = row.index;
    }
    return hit;
  }
}
