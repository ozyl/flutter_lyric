import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/widgets.dart';
import 'package:flutter/rendering.dart';
import '../preset/lyric_effects.dart';
import '../preset/lyric_preset.dart';

class EdgeFade {
  static bool perRow(LyricPreset preset, bool reduceMotion) =>
      preset.effects.edgeTransform.rotateFade &&
      preset.effects.edgeFade.enabled &&
      preset.hasPerspective &&
      preset.effects.edgeTransform.rotateZ != 0 &&
      !reduceMotion;

  Rect? _bounds;
  LyricEdgeFade? _fade;
  ui.Shader? _shader;
  ui.Shader shader(Rect bounds, LyricEdgeFade fade) {
    if (_bounds != bounds || _fade != fade) {
      final stops = fade.resolve(bounds.height);
      _shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [
            Color(0x00FFFFFF),
            Color(0xFFFFFFFF),
            Color(0xFFFFFFFF),
            Color(0x00FFFFFF)
          ],
          stops: [
            0,
            stops[0],
            1 - stops[1],
            1
          ]).createShader(bounds);
      _bounds = bounds;
      _fade = fade;
    }
    return _shader!;
  }
}

/// Map the viewport edges into each paragraph before painting its glyphs.
/// A whole baseline fades when its outermost end approaches the clip.
class RowFade {
  final double height;
  final double top;
  final double bottom;

  RowFade(LyricEdgeFade fade, this.height)
      : top = fade.isFraction ? fade.top * height : fade.top,
        bottom = fade.isFraction ? fade.bottom * height : fade.bottom;

  /// Null means the row has faded out entirely and is no longer tappable.
  RowMask? resolve(Rect bounds, Matrix4? projection, double localHeight) {
    final projected = projection == null
        ? bounds
        : MatrixUtils.transformRect(projection, bounds);
    final above = projected.top;
    final below = height - projected.bottom;
    if ((top == 0 || above >= top) && (bottom == 0 || below >= bottom)) {
      return const RowMask();
    }
    // The projected bounding box includes the rise along the baseline.
    // Measure the vertical scale along one column instead.
    final dy = projection == null
        ? bounds.height
        : MatrixUtils.transformPoint(projection, bounds.bottomCenter).dy -
            MatrixUtils.transformPoint(projection, bounds.topCenter).dy;
    if (dy <= 0 ||
        (top > 0 && above + dy <= 0) ||
        (bottom > 0 && below + dy <= 0)) {
      return null;
    }
    // A very long row can cross both edges at once. Only constrain the
    // visible interval at edges that actually fade.
    final extent = top > 0 && bottom > 0 ? dy + above + below : height;
    if (extent <= 0) return null;
    final scale = localHeight / dy;
    final start =
        top > 0 ? -above * scale : localHeight + (below - height) * scale;
    final span = math.max(top + bottom, extent);
    const clear = Color(0x00FFFFFF);
    const opaque = Color(0xFFFFFFFF);
    final colors = [
      top == 0 ? opaque : clear,
      opaque,
      opaque,
      bottom == 0 ? opaque : clear
    ];
    return RowMask.faded(ui.Gradient.linear(
        Offset(0, start),
        Offset(0, start + extent * scale),
        colors,
        [0, top / span, 1 - bottom / span, 1]));
  }
}

class RowMask {
  final Paint? paint;
  const RowMask() : paint = null;
  RowMask.faded(ui.Shader shader)
      : paint = (Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = shader);
}

/// Always keep this widget in the tree so enabling/disabling a fade does not
/// replace the Scrollable state. Flutter owns the mask layer and its resources.
class LyricEdgeMask extends SingleChildRenderObjectWidget {
  final LyricEdgeFade fade;
  final EdgeFade cache;
  const LyricEdgeMask(
      {Key? key,
      required this.fade,
      required this.cache,
      required Widget child})
      : super(key: key, child: child);
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderEdgeMask(fade.enabled, (bounds) => cache.shader(bounds, fade));
  @override
  void updateRenderObject(
      BuildContext context, covariant _RenderEdgeMask renderObject) {
    renderObject.enabled = fade.enabled;
    renderObject.shaderCallback = (bounds) => cache.shader(bounds, fade);
  }
}

class _RenderEdgeMask extends RenderShaderMask {
  bool _enabled;
  _RenderEdgeMask(this._enabled, ShaderCallback callback)
      : super(shaderCallback: callback, blendMode: BlendMode.dstIn);
  set enabled(bool value) {
    if (value == _enabled) return;
    _enabled = value;
    markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => _enabled && child != null;
  @override
  void paint(PaintingContext context, Offset offset) {
    if (_enabled) {
      super.paint(context, offset);
    } else {
      layer = null;
      if (child != null) context.paintChild(child!, offset);
    }
  }
}
