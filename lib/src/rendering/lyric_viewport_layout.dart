import 'dart:math' as math;
import 'package:flutter/rendering.dart';
import '../model/lyric_document.dart';
import '../preset/lyric_effects.dart';
import 'lyric_layout.dart';
import 'lyric_transitions.dart';
import 'resolved_preset.dart';
import 'spatial_scene.dart';

/// Owns the primary paragraph set, either the entire scrollable list or
/// a single active row. Only a transition or spatial scene can take it over.
class LyricViewportLayout {
  LyricLayout? _current;
  LyricLayout? get current => _current;
  Size _size = Size.zero;
  Size get size => _size;
  bool _replace = true;
  bool _awaitingDocument = true;
  bool get awaitingDocument => _awaitingDocument;
  bool _dirty = true;
  bool get dirty => _dirty;

  void invalidate({bool replace = false}) {
    _dirty = true;
    _replace = _replace || replace;
  }

  void resetDocument() {
    _current?.dispose();
    _current = null;
    _awaitingDocument = true;
    invalidate(replace: true);
  }

  void captureExit(LyricTransitions transitions, int next, Duration previous) {
    if (transitions.captureExit(next, previous)) _current = null;
  }

  void layout(LyricDocument? document, ResolvedPreset style, Size viewport,
      LyricTransitions transitions, SpatialScene? scene, int? countdown,
      {int? lastLyricIndex}) {
    final changedSize = size != viewport;
    // A spatial countdown already owns the upcoming paragraph. Keep its
    // layout when the controller reaches the lyric's actual timestamp.
    final active = scene != null && countdown != null
        ? countdown
        : transitions.activeIndex;
    final preset = style.preset;
    final activeOnly = preset.displayMode == LyricDisplayMode.activeLine;
    if (scene != null) {
      final incoming = !_replace && !changedSize
          ? scene.takePeer(active, _current, style)
          : null;
      if (incoming != null) {
        _current = incoming;
      } else {
        scene.clear();
      }
    }
    final old = _current;
    final rebuild = _replace ||
        old == null ||
        (activeOnly && !old.contains(active)) ||
        old.contentWidth !=
            math.max(0, viewport.width - style.padding.horizontal);
    final previous = !activeOnly && !rebuild && !changedSize
        ? transitions.captureReflow(old)
        : const <int, double>{};
    _size = viewport;
    if (document == null ||
        document.lines.isEmpty ||
        (activeOnly && active < 0)) {
      old?.dispose();
      _current = null;
    } else if (rebuild) {
      old?.dispose();
      _current = transitions.takeOutgoing(active) ??
          LyricLayout.compute(document, style, size,
              onlyIndex: activeOnly ? active : null,
              lastLyricIndex: lastLyricIndex);
    } else {
      _current = old.restyle(style, size);
    }

    final current = _current;
    if (current != null) {
      current.countdownIndex = activeOnly ? null : countdown;
      transitions.applyReflow(current, previous);
    }
    _replace = false;
    _awaitingDocument = _dirty = false;
  }

  double _countdownOffset(LyricLayout current, int active, int next) {
    final preset = current.style.preset;
    return current.countdownTop(next, active) +
        preset.motion.lineTransition.state(false).offset.dy +
        preset.countdown.height / 2 -
        preset.layout.activeAnchor.resolve(size.height);
  }

  double followOffset(int active, double minScrollExtent) {
    final current = _current;
    if (current == null) return minScrollExtent;
    final countdown = current.countdownIndex;
    if (countdown != null) {
      return _countdownOffset(current, active, countdown);
    }
    if (!current.contains(active)) return minScrollExtent;
    return current.lineOffsetY(
        active, active, current.style.preset.layout.activeAnchor);
  }

  /// Order matters: correct a shrinking scroll range before Flutter can
  /// interpret a fractional overshoot as a manual scroll.
  void applyDimensions(ViewportOffset offset, LyricTransitions transitions,
      {required bool alignToAnchor,
      required bool preserveReflow,
      double? selectionOffset}) {
    final active = transitions.activeIndex;
    final scrollY = offset.hasPixels ? offset.pixels : 0.0;
    offset.applyViewportDimension(size.height);
    var min = 0.0;
    var max = 0.0;
    final current = _current;
    if (current != null && current.metrics.isNotEmpty) {
      final style = current.style;
      final preset = style.preset;
      final first = current.firstIndex;
      final last = first + current.metrics.length - 1;
      min = math.min(
          -style.padding.top,
          math.min(
              current.lineOffsetY(first, active, preset.layout.activeAnchor),
              current.lineOffsetY(
                  first, active, preset.layout.selectionAnchor)));
      max = math.max(
          current.contentHeight(active) - size.height + style.padding.bottom,
          math.max(
              current.lineOffsetY(last, active, preset.layout.activeAnchor),
              current.lineOffsetY(
                  last, active, preset.layout.selectionAnchor)));
      max = math.max(min, max);
      final countdown = current.countdownIndex;
      if (countdown != null) {
        min = math.min(min, _countdownOffset(current, active, countdown));
      }
    }
    final pixels = alignToAnchor
        ? followOffset(active, min)
        : (selectionOffset ?? scrollY).clamp(min, max).toDouble();
    if (pixels != scrollY) {
      final correction = pixels - scrollY;
      if (preserveReflow && !transitions.isComplete) {
        transitions.correctScroll(correction);
      }
      offset.correctBy(correction);
      // correctBy adds a delta. Even a rounding error past the new boundary
      // can start a native scroll that the view interprets as browsing.
      if (offset.pixels < min || offset.pixels > max) {
        offset.correctBy(pixels - offset.pixels);
      }
    }
    offset.applyContentDimensions(min, max);
  }

  void dispose() {
    _current?.dispose();
    _current = null;
  }
}
