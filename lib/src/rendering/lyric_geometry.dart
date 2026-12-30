import 'dart:math' as math;
import 'package:flutter/rendering.dart';
import '../model/lyric_document.dart' show hasLyricText;
import '../preset/lyric_effects.dart';
import '../preset/lyric_preset.dart';
import 'edge_fade.dart';
import 'lyric_camera.dart';
import 'lyric_cylinder.dart';
import 'lyric_layout.dart';
import 'lyric_paint_source.dart';
import 'resolved_preset.dart';

/// The viewport's coordinate system. List perspective is constant until
/// configuration or size changes. Per-row transforms are sampled on demand.
class LyricGeometry {
  final ResolvedPreset style;
  final Size size;
  final bool reduceMotion;
  LyricPreset get preset => style.preset;
  late final RowFade? rowFade = EdgeFade.perRow(preset, reduceMotion)
      ? RowFade(preset.effects.edgeFade, size.height)
      : null;
  late final double contentWidth =
      math.max(0, size.width - style.padding.horizontal);
  Matrix4? _listProjection;
  Matrix4? _inverseListProjection;
  Matrix4? get listProjection => _listProjection;
  bool _hasLineTransform = false;
  late Rect _flatViewport;
  LyricCylinder? _followCylinder, _browseCylinder;
  LyricCylinder? cylinder(bool following) =>
      following ? _followCylinder : _browseCylinder;
  late final Rect _followViewport =
      _followCylinder?.unroll(_flatViewport) ?? _flatViewport;
  late final Rect _browseViewport =
      _browseCylinder?.unroll(_flatViewport) ?? _flatViewport;
  Rect flatViewport(bool following) =>
      following ? _followViewport : _browseViewport;

  LyricGeometry(this.style, this.size, this.reduceMotion) {
    final viewport = Offset.zero & size;
    _flatViewport = viewport;
    if (!preset.hasPerspective || reduceMotion || size.isEmpty) return;
    final edge = preset.effects.edgeTransform;
    if (edge.rotateY != 0) {
      // A single camera and vertical axis for the entire scrolling surface.
      // Restrict the rotation to z = 0 so we can invert it for taps. The
      // focal length keeps the vanishing point outside the view up to 60°.
      final yaw = edge.rotateY * math.pi / 180;
      final focal = math.max(2 * size.width, size.height);
      final center = viewport.center;
      final projection = Matrix4.translationValues(center.dx, center.dy, 0)
        ..multiply(Matrix4.identity()
          ..setEntry(0, 0, math.cos(yaw))
          ..setEntry(3, 0, math.sin(yaw) / focal))
        ..multiply(Matrix4.translationValues(-center.dx, -center.dy, 0));
      _listProjection = projection;
      final inverse = Matrix4.inverted(projection);
      _inverseListProjection = inverse;
      // Rows beyond the flat viewport can be visible on the far side.
      _flatViewport = MatrixUtils.transformRect(inverse, viewport);
    }
    if (edge.cylinderCurvature > 0) {
      final radius = size.height / (2 * edge.cylinderCurvature);
      if (radius.isFinite) {
        _followCylinder = LyricCylinder(activeAnchorY, radius);
        _browseCylinder = LyricCylinder(
            preset.layout.selectionAnchor.resolve(size.height), radius);
      }
    }
    _hasLineTransform = edge.rotateX != 0 ||
        edge.rotateZ != 0 ||
        edge.offsetX != 0 ||
        edge.scale != 1;
    if (!_hasLineTransform) return;
    final reach = size.width * (edge.rotateX == 0 ? 1 : 2);
    final dy = reach * math.sin(edge.rotateZ.abs() * math.pi / 180);
    _flatViewport = _flatViewport.inflate(dy);
    final dx = edge.offsetX.abs();
    _flatViewport = Rect.fromLTRB(_flatViewport.left - dx, _flatViewport.top,
        _flatViewport.right + dx, _flatViewport.bottom);
  }

  // Vertical padding reserves reading space for overlaid player controls.
  // Keep the actual viewport intact so a travelling lyric can cross it.
  EdgeInsets get _readingInsets {
    final padding = style.padding;
    return (preset.hasCamera || style.mist != null) &&
            padding.isNonNegative &&
            padding.vertical < size.height
        ? padding
        : EdgeInsets.zero;
  }

  double get activeAnchorY {
    final insets = _readingInsets;
    return insets.top +
        preset.layout.activeAnchor.resolve(size.height - insets.vertical);
  }

  Rect get readingBounds => _readingInsets.deflateRect(Offset.zero & size);

  double contentX(double width) => style.contentOffsetX(width, contentWidth);

  double get pivotX => contentX(0);

  Rect baseRect(LyricLayout layout, int index, bool active, double top) =>
      Rect.fromLTWH(style.padding.left, top, layout.contentWidth,
          layout.getLineHeight(active, index));

  Rect _flatBounds(
      int index, LyricLayout layout, Rect rect, LyricLineVisualState state,
      {required bool content}) {
    if (preset.hasCamera) return _paragraph(index, layout, rect);
    if (!content && preset.layout.layoutMode == LyricLayoutMode.dualStyle) {
      rect = Rect.fromLTWH(0, rect.top, size.width, rect.height);
    }
    return Rect.fromLTWH(
        (style.padding.left + pivotX) * (1 - state.scale) +
            rect.left * state.scale +
            state.offset.dx,
        rect.top + state.offset.dy,
        rect.width * state.scale,
        rect.height * state.scale);
  }

  Rect _paragraph(int index, LyricLayout layout, Rect rect,
      {bool active = true}) {
    if (rect.isEmpty) return rect;
    final metric = layout.metric(index);
    final width = active
        ? math.max(
            metric.activeWidth,
            metric.hasTranslation
                ? metric.activeTranslationTextPainter.width
                : 0.0)
        : math.max(metric.width, metric.translationWidth);
    return Rect.fromLTWH(
        rect.left + contentX(width), rect.top, width, rect.height);
  }

  /// Preserve the reserved reading area with motion disabled. Only shrink
  /// text if the laid-out block itself is too tall. Never animate this fit.
  Matrix4? _staticFit(Rect rect) {
    final insets = _readingInsets;
    final height = size.height - insets.vertical;
    if (height <= 0) return null;
    final scale = math.min(1.0, height / rect.height);
    final bottom = size.height - insets.bottom;
    final top = rect.top
        .clamp(insets.top, math.max(insets.top, bottom - rect.height * scale))
        .toDouble();
    if (scale == 1 && top == rect.top) return null;
    return Matrix4.translationValues(
        rect.center.dx * (1 - scale), top - rect.top * scale, 0)
      ..multiply(Matrix4.diagonal3Values(scale, scale, 1));
  }

  /// Turn two flat paragraphs around a horizontal axis. Each face moves
  /// past the projected edge of its neighbor, so different wrapping, anchor
  /// targets and entrance/exit durations don't put text on top of text.
  Matrix4 lineRoll(
      Rect rect, double activity, bool below, Rect peer, double peerActivity) {
    final curvature = preset.effects.edgeTransform.cylinderCurvature;
    double heightFactor(double value) {
      final cosine = math.sin(value * math.pi / 2);
      // At 100% this is a quarter turn. Keep the same endpoints for
      // shallower or tighter rolls, including values close to zero.
      return cosine * (1 + (1 - curvature) * (1 - cosine));
    }

    final axis = activeAnchorY;
    final extent =
        peer.isEmpty ? 0.0 : (below ? peer.bottom - axis : axis - peer.top);
    final sine = math.cos(activity * math.pi / 2);
    final travel = extent * heightFactor(peerActivity) +
        preset.layout.lineSpacing / 2 * sine;
    final scale = math.max(.0001, heightFactor(activity));
    // The inner edge stays on the hinge. Only the far edge recedes, so
    // the projected bounds and inverse used for taps remain well defined.
    final x = size.width / 2;
    final y = below ? rect.top : rect.bottom;
    final hinge = axis + (y - axis) * scale + (below ? travel : -travel);
    final focal = math.max(1.5 * size.width, 4 * rect.height);
    final slope = (below ? sine : -sine) / focal;
    return Matrix4.translationValues(x, hinge, 0)
      ..multiply(Matrix4.diagonal3Values(1, scale, 1)..setEntry(3, 1, slope))
      ..multiply(Matrix4.translationValues(-x, -y, 0));
  }

  Matrix4? localProjection(int index, Rect rect, LyricLayout layout,
      {required bool active,
      required LyricLineVisualState state,
      required bool following,
      Matrix4? lineRoll,
      Rect? countdown,
      required LyricCameraFrame? camera}) {
    if (rect.isEmpty) return null;
    if (lineRoll != null) return lineRoll;
    // Fit the dots with their preview. Only the lyric remains tappable.
    if (countdown != null) rect = rect.expandToInclude(countdown);
    if (camera != null) {
      if (!camera.contains(index)) return null;
      return camera.projection(index, size,
          Offset(size.width / 2, activeAnchorY), rect, _readingInsets);
    }
    // Both reduced motion and a disabled TickerMode skip the camera frame.
    if (countdown != null || style.mist != null || preset.hasCamera) {
      return _staticFit(rect);
    }
    final roll = cylinder(following);
    final strip = roll?.front(rect) ?? rect;
    final wrap = roll?.projection(strip);
    if (roll != null && wrap == null) return null;
    if (!_hasLineTransform) return wrap;
    final anchor =
        following ? preset.layout.activeAnchor : preset.layout.selectionAnchor;
    final targetY = rect.top +
        layout.anchorOffsetY(index, active, anchor.target) * state.scale;
    final distance = targetY - anchor.resolve(size.height);
    if (distance.abs() < .001) return wrap;
    if (wrap != null) rect = MatrixUtils.transformRect(wrap, strip);
    final edge = preset.effects.edgeTransform;
    final t = (2 * distance / size.height).clamp(-1.0, 1.0);
    final radians = t * math.pi / 180;
    final scale = 1 + (edge.scale - 1) * t.abs();
    final x = style.padding.left + pivotX + state.offset.dx;
    final y = rect.center.dy;
    final plane = Matrix4.diagonal3Values(scale, scale, 1);
    if (edge.rotateX != 0) {
      // Keep W >= 1/2 and W >= cos(pitch) so pitch alone never expands
      // the original vertical hit area, even for tall wrapped entries.
      final pitch = edge.rotateX * radians;
      final cosine = math.cos(pitch);
      final slope = math.sin(pitch) / math.max(size.height, rect.height);
      final limit = 2 * (1 - cosine) / rect.height;
      plane
        ..setEntry(1, 1, scale * cosine)
        ..setEntry(3, 1, slope.clamp(-limit, limit));
    }
    final transform = Matrix4.translationValues(x + edge.offsetX * t * t, y, 0)
      ..rotateZ(edge.rotateZ * radians)
      ..multiply(plane)
      ..multiply(Matrix4.translationValues(-x, -y, 0));
    if (wrap != null) transform.multiply(wrap);
    return transform;
  }

  /// Compose before bounding the corners to keep perspective geometry exact.
  Matrix4? combine(Matrix4? line) {
    final list = _listProjection;
    if (line == null) return list;
    if (list == null) return line;
    return Matrix4.copy(list)..multiply(line);
  }

  /// Prepare only candidate rows. Flat scrolling lists can reject a row
  /// before any matrix work. A travelling paragraph must be projected first.
  LyricPaintRow? row(int index, LyricLayout layout,
      {required bool active,
      required double top,
      required LyricLineVisualState state,
      required bool following,
      required LyricCameraFrame? camera,
      Matrix4? lineRoll,
      Rect? countdown,
      double sigma = 0,
      double ripple = 0,
      bool cull = false,
      bool content = false}) {
    // A trailing silence can be active in the controller while the camera
    // still shows only the departing lyric.
    if (camera != null && !camera.contains(index)) return null;
    if (lineRoll != null) {
      if (state.activity <= .12) return null;
      // Fade edge-on faces before individual strokes collapse to hairlines.
      if (state.activity < .56) {
        final t = (state.activity - .12) / .44;
        state = LyricLineVisualState(
            offset: state.offset,
            scale: state.scale,
            opacity: state.opacity * t * t * (3 - 2 * t),
            blurSigma: state.blurSigma,
            activity: state.activity);
      }
    }
    final base = baseRect(layout, index, active, top);
    final bounds = _flatBounds(index, layout, base, state, content: content);
    final padding =
        (sigma * 3 + preset.motion.wordEffects.extent) * state.scale;
    final padded = padding == 0 ? bounds : bounds.inflate(padding);
    // Mist can move an out-of-bounds pixel anchor back into a shorter view.
    final projectFirst = preset.hasCamera ||
        style.mist != null ||
        countdown != null ||
        lineRoll != null;
    if (cull && !projectFirst && !padded.overlaps(flatViewport(following))) {
      return null;
    }
    final matrix = localProjection(index, bounds, layout,
        active: active,
        state: state,
        following: following,
        lineRoll: lineRoll,
        camera: camera,
        countdown: countdown);
    if (cull && projectFirst) {
      final projected =
          matrix == null ? padded : MatrixUtils.transformRect(matrix, padded);
      if (!projected.overlaps(_flatViewport)) return null;
    }
    final roll = cylinder(following);
    if (roll != null && matrix == null) return null;
    final visible = roll?.front(bounds) ?? bounds;
    Paint? fade;
    final edges = rowFade;
    if (cull && edges != null) {
      // Short lines reach the clip later. Measure the text and translation
      // independently of the full-width tap target.
      final text = _paragraph(index, layout, base, active: active);
      final ink = _flatBounds(index, layout, text, state, content: true);
      final mask = edges.resolve(ink, combine(matrix), base.height);
      if (mask == null) return null;
      fade = mask.paint;
    }
    return LyricPaintRow(
        index: index,
        layout: layout,
        active: active,
        top: top,
        visual: state,
        sigma: sigma,
        ripple: ripple,
        bounds: visible,
        cylinder: roll != null && roll.needsStrips(visible) ? roll : null,
        projection: matrix,
        fade: fade,
        stableHighlight: camera != null);
  }

  Rect projected(LyricPaintRow? row) {
    if (row == null) return Rect.zero;
    final projection = combine(row.projection);
    return projection == null
        ? row.bounds
        : MatrixUtils.transformRect(projection, row.bounds);
  }

  /// Traverse back to front in exactly the same coordinate spaces as paint.
  int? hitTest(Offset position, Iterable<LyricPaintRow> rows) {
    if (preset.hasCamera && !(Offset.zero & size).contains(position)) {
      return null;
    }
    final inverse = _inverseListProjection;
    if (inverse != null) {
      position = MatrixUtils.transformPoint(inverse, position);
    }
    for (final row in rows.toList().reversed) {
      final projection = row.projection;
      final point = projection == null
          ? position
          : MatrixUtils.transformPoint(Matrix4.inverted(projection), position);
      if (!row.bounds.contains(point)) continue;
      // A silent incoming row can overlap a still-visible outgoing lyric.
      if (preset.displayMode == LyricDisplayMode.activeLine &&
          !hasLyricText(row.layout.metric(row.index).line,
              showTranslation: preset.text.showTranslation)) {
        continue;
      }
      return row.index;
    }
    return null;
  }
}
