import 'package:flutter/widgets.dart';

import '../model/lyric_document.dart';
import '../model/lyric_gap.dart';
import '../preset/lyric_effects.dart';
import 'lyric_camera.dart';
import 'lyric_layout.dart';
import 'resolved_preset.dart';

/// The optional second paragraph, camera and line entrance of one spatial view.
/// Playback samples drive the camera. A short local animation is needed only
/// when a player supplies play/pause events. Listeners observe layer removal
/// separately from the per-frame [repaint] callback.
class SpatialScene extends ChangeNotifier {
  final TickerProvider vsync;
  final VoidCallback repaint;

  LyricCameraShot? _shot;
  LyricCameraFrame? _frame;
  LyricCameraFrame? get frame => _frame;
  LyricLayout? _peer;
  LyricLayout? get peer => _peer;
  int? _lastLyric;

  AnimationController? _reveal;
  bool _manual = true;
  bool _hasPlayed = false;
  bool _showLines = false;
  bool _disposed = false;

  SpatialScene({required this.vsync, required this.repaint});

  /// Release geometry on layout invalidation without losing playback history.
  void clear() {
    _shot = null;
    _frame = null;
    _peer?.dispose();
    _peer = null;
  }

  /// Transfer ownership on a turn, including a same-style parent rebuild.
  /// On failure the caller still owns [current] and the scene owns [peer].
  LyricLayout? takePeer(
      int active, LyricLayout? current, ResolvedPreset style) {
    final incoming = _peer;
    if (incoming == null || incoming.firstIndex != active) return null;
    if (!style.samePresentation(incoming.style)) return null;
    _peer = current;
    _frame = null;
    _shot = null;
    return incoming;
  }

  void sample(LyricDocument document, int active, LyricGapTimeline? gaps,
      ResolvedPreset style, Size size, Duration position) {
    final shot = _shot ??= LyricCameraShot(
        document, active, gaps, style.preset.countdown,
        lastLyricIndex: _lastLyric ??= _lastLyricIndex(document));
    final next = shot.sample(position);
    _frame = next;
    final neighbor = next.first == active ? next.second : next.first;
    if (neighbor == _peer?.firstIndex) return;
    _peer?.dispose();
    _peer = neighbor == null
        ? null
        : LyricLayout.compute(document, style, size, onlyIndex: neighbor);
  }

  // Look through trailing silence only once per document. A lyric superseded
  // by a blank with the exact same timestamp should never become visible.
  static int _lastLyricIndex(LyricDocument document) {
    final lines = document.lines;
    final index = lines.lastIndexWhere((line) =>
        line.text.trim().isNotEmpty ||
        (line.translation?.trim().isNotEmpty ?? false));
    if (index < 0 ||
        (index + 1 < lines.length &&
            lines[index].start == lines[index + 1].start)) {
      return lines.length - 1;
    }
    return index;
  }

  bool get hasLineLayer => _showLines || _reveal?.isDismissed == false;

  AnimationController _createReveal() => AnimationController(
        vsync: vsync,
        duration: const Duration(milliseconds: 700),
        reverseDuration: const Duration(milliseconds: 500),
      )
        ..addListener(repaint)
        ..addStatusListener((status) {
          if (status == AnimationStatus.dismissed && !_showLines) {
            notifyListeners();
          }
        });

  void sync({
    required LyricCamera camera,
    required bool enabled,
    required bool hasActive,
    required bool manual,
    required bool advancing,
    bool newDocument = false,
  }) {
    final reenabled = !_showLines && camera.showLines;
    _showLines = camera.showLines;
    _manual = manual;
    if (newDocument) _lastLyric = null;
    if (newDocument || manual) {
      _hasPlayed = false;
      final previous = _reveal;
      if (previous != null) {
        _reveal = null;
        previous.dispose();
        if (!_showLines) notifyListeners();
      }
      if (manual) return;
    }
    // An explicit toggle while paused also applies to a hidden route or
    // countdown. There may be no new play event when the view returns.
    if (reenabled && _hasPlayed && !advancing) {
      (_reveal ??= _createReveal()).value = 1;
    }
    final reveal = _reveal;
    if (!enabled || !hasActive) {
      // TickerMode and countdowns temporarily hide the scene. Stop the clock
      // explicitly so reattaching it cannot skip ahead by the hidden duration.
      if (reveal != null) {
        if (!_showLines && !reveal.isDismissed) {
          reveal.reset();
        } else if (reveal.isAnimating) {
          reveal.stop();
        }
      }
      return;
    }
    if (advancing) _hasPlayed = true;
    if (!_showLines) {
      if (reveal != null &&
          !reveal.isDismissed &&
          reveal.status != AnimationStatus.reverse) {
        reveal.reverse();
      }
    } else if (!advancing) {
      if (reveal != null && reveal.isAnimating) reveal.stop();
    } else if (reveal == null ||
        (!reveal.isCompleted &&
            (!reveal.isAnimating ||
                reveal.status == AnimationStatus.reverse))) {
      (_reveal ??= _createReveal()).forward();
    }
  }

  void paintLines(
      Canvas canvas, Size size, ResolvedPreset style, Duration position) {
    final current = _frame;
    final camera = style.preset.camera;
    if (current == null || camera.lineOpacity == 0 || size.isEmpty) return;
    // Manual positions are deterministic, even after seeking backwards.
    final reveal = _manual
        ? (_showLines && position > Duration.zero ? current.entrance : 0.0)
        : _reveal?.value ?? 0.0;
    if (reveal == 0) return;
    final text = style.activeTextStyle;
    current.paintLines(
        canvas,
        size,
        camera,
        text.color ?? text.foreground?.color ?? const Color(0xFFFFFFFF),
        reveal);
  }

  @override
  void removeListener(VoidCallback listener) {
    // A builder can detach after a preset switch disposed its old scene.
    // Flutter 2 disallows removing listeners from a closed notifier.
    if (!_disposed) super.removeListener(listener);
  }

  @override
  void dispose() {
    _disposed = true;
    clear();
    _reveal?.dispose();
    super.dispose();
  }
}
