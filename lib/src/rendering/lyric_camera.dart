import 'dart:math' as math;
import 'package:flutter/rendering.dart';

import '../compat/painting.dart';
import '../model/lyric_document.dart';
import '../model/lyric_gap.dart';
import '../preset/lyric_countdown.dart';
import '../preset/lyric_effects.dart';

/// Sample the same shot on a seek and during continuous playback. At the
/// timestamp both lyrics are in view, on opposite sides of the camera.
class LyricCameraShot {
  static const _minShot = 300000;
  static const _maxHalfTurn = 500000;
  static const _outroDuration = 750000;
  final _Plane _current;
  final _Plane? _previous, _next;
  final _Plane? _trailingBlank;
  final int _enter, _exit, _opening;
  LyricCameraShot._(this._current, this._previous, this._next, this._enter,
      this._exit, this._opening,
      [this._trailingBlank]);

  static Duration lastLineEnd(List<LyricLine> lines, int index,
      {bool showTranslation = true}) {
    final (:end, :fallbackStart) = lyricEnding(lines[index]);
    if (end != null) return end;
    final fallback = fallbackStart + const Duration(seconds: 4);
    if (index + 1 == lines.length) return fallback;
    final next = lines[index + 1].start;
    if (next <= fallback) return next;
    // A lyric superseded by a blank at the same time still bounds the
    // previous LRC interval. Only a pure silence marker gets the 4s cap.
    for (var i = index + 1; !isLastAtTimestamp(lines, i); i++) {
      if (hasLyricText(lines[i], showTranslation: showTranslation)) return next;
    }
    return fallback;
  }

  factory LyricCameraShot(LyricDocument document, int index,
      LyricGapTimeline? gaps, LyricCountdown countdown,
      {int? lastLyricIndex, bool showTranslation = true}) {
    final lines = document.lines;
    final lastIndex = lastLyricIndex ?? lines.length - 1;
    late final lastEnd =
        lastLineEnd(lines, lastIndex, showTranslation: showTranslation)
            .inMicroseconds;

    LyricGap? countdownBefore(Duration boundary) =>
        gaps?.at(boundary - const Duration(microseconds: 1), countdown);

    int endOf(int i) {
      if (i >= lastIndex) return lastEnd;
      final next = lines[i + 1].start;
      // A preview takes over the camera as soon as its countdown appears.
      // A credit or a blank can fall entirely inside that preview.
      final gap = countdownBefore(next);
      if (gap == null) return next.inMicroseconds;
      return math.max(lines[i].start.inMicroseconds,
          gap.displayStart(countdown).inMicroseconds);
    }

    if (index > lastIndex) {
      // Keep the final paragraph only while it leaves. After that the
      // blank owns the same backdrop, so the old layout can be released.
      final start = lines[lastIndex].start.inMicroseconds;
      final end = endOf(lastIndex);
      _Plane plane(int i) => _Plane(i, start, end, const _Point(0, 0, 0));
      return LyricCameraShot._(
          plane(lastIndex), null, null, 0, 0, 0, plane(index));
    }

    bool hasText(int i) =>
        hasLyricText(lines[i], showTranslation: showTranslation);

    // Entries superseded at this timestamp never appeared before this cue.
    bool previousCueHasText() {
      for (var i = index - 1; i >= 0; i--) {
        if (isLastAtTimestamp(lines, i)) return hasText(i);
      }
      return false;
    }

    // Only the last cue at a timestamp can be played. A blank or a hidden
    // translation must not turn one short opening lyric into a credit roll.
    bool hasOpeningCredits() {
      var count = 0;
      for (var i = 0; i <= lastIndex; i++) {
        if (lines[i].start.inMicroseconds >= _minShot) break;
        if (!isLastAtTimestamp(lines, i) || !hasText(i)) continue;
        if (++count == 3) return true;
      }
      return false;
    }

    bool connected(int next) {
      if (next <= 0 || next > lastIndex) return false;
      final boundary = lines[next].start;
      // The controller selects the last entry at a shared timestamp. Do
      // not fly through skipped duplicates, blanks or the end of a countdown.
      if (lines[next - 1].start == boundary ||
          (next + 1 < lines.length && lines[next + 1].start == boundary) ||
          !hasText(next - 1) ||
          !hasText(next)) {
        return false;
      }
      return countdownBefore(boundary) == null;
    }

    // Use the same speed on both sides of the boundary, even when a
    // fast sequence ends in a long sustained phrase.
    int halfTurn(int next) {
      if (!connected(next)) return 0;
      final boundary = lines[next].start.inMicroseconds;
      final shorter = math.min(boundary - lines[next - 1].start.inMicroseconds,
          endOf(next) - boundary);
      return shorter < _minShot ? 0 : math.min(_maxHalfTurn, shorter ~/ 3);
    }

    // Keep the active plane at the origin. The two shots that meet at a
    // boundary use the same displacement, in opposite local coordinates.
    _Plane? neighbor(int i, int duration) {
      if (duration == 0) return null;
      final boundary = lines[math.max(i, index)].start;
      final travel = _Point.travel(boundary, 2 * duration);
      return _Plane(i, lines[i].start.inMicroseconds, endOf(i),
          i < index ? travel * -1 : travel);
    }

    final enter = halfTurn(index), exit = halfTurn(index + 1);
    final start = lines[index].start;
    final end = endOf(index);
    final credits = start.inMicroseconds < _minShot && hasOpeningCredits();
    final previewed = countdownBefore(start) != null;
    final current = _Plane(
        index, start.inMicroseconds, end, const _Point(0, 0, 0),
        intro: !previewed && credits && index < lastIndex && end < _minShot);
    // A countdown has already brought the next lyric into view.
    final opening = !current.intro &&
        enter == 0 &&
        !previewed &&
        (credits || !previousCueHasText());
    return LyricCameraShot._(
        current,
        neighbor(index - 1, enter),
        neighbor(index + 1, exit),
        enter,
        exit,
        opening
            ? math.min(_maxHalfTurn, (current.end - current.start) ~/ 3)
            : 0);
  }

  LyricCameraFrame sample(Duration position, {required bool hold}) {
    // Several credit entries can flash by in the first few frames. Hold
    // one opening composition until the first sustained line flies in.
    if (_current.intro && !hold) {
      return LyricCameraFrame._(_current, null, 0, 0, 0, 1);
    }
    final start = _current.start, end = _current.end;
    // Preview the next plane and its strokes on the playback clock. The
    // upcoming line's turn and word timings still begin at their timestamps.
    final time = position.inMicroseconds;
    final seconds = time / Duration.microsecondsPerSecond;
    if (time < start) {
      return LyricCameraFrame._(_current, null, 0, seconds, 0);
    }
    if (time < start + _enter) {
      return LyricCameraFrame._(_previous!, _current,
          .5 + .5 * (time - start) / _enter, seconds, _enter / _maxHalfTurn);
    }
    if (_exit > 0 && time > end - _exit) {
      return LyricCameraFrame._(_current, _next,
          .5 * (1 - (end - time) / _exit), seconds, _exit / _maxHalfTurn);
    }
    var flight = 0.0;
    if (time < start + _opening) {
      // Ease in quickly so the first sung word becomes readable early.
      final remaining = 1 - (time - start) / _opening;
      flight = remaining * remaining * remaining;
    } else if (!hold && time > end) {
      flight = -_smooth((time - end) / _outroDuration);
    }
    final plane = flight == -1 ? _trailingBlank ?? _current : _current;
    return LyricCameraFrame._(plane, null, 0, seconds, 0, flight);
  }
}

double _smooth(double t) {
  final p = t.clamp(0.0, 1.0);
  return p * p * (3 - 2 * p);
}

// World units use a 1000 x 560 reference frame.
const _focal = 820.0;

class _Plane {
  final int index, start, end;
  final _Point origin;
  final bool intro;
  _Plane(this.index, this.start, this.end, this.origin, {this.intro = false});
  late final List<_Line> lines = _linesFor(this);
}

class _Point {
  final double x, y, z;
  const _Point(this.x, this.y, this.z);

  // Vary the heading, rise and depth independently. Scale all three by
  // the time available for the turn, including long-to-short transitions.
  factory _Point.travel(Duration boundary, int turnMicros) {
    final t = boundary.inMicroseconds / Duration.microsecondsPerSecond;
    return _Point(280 * math.cos(.42 * t - .9) + 55 * math.sin(.9 * t),
            235 * math.sin(.51 * t + .5), 245 * math.cos(.35 * t)) *
        (turnMicros / Duration.microsecondsPerSecond);
  }

  _Point operator +(_Point b) => _Point(x + b.x, y + b.y, z + b.z);
  _Point operator -(_Point b) => _Point(x - b.x, y - b.y, z - b.z);
  _Point operator *(double k) => _Point(x * k, y * k, z * k);
  double dot(_Point b) => x * b.x + y * b.y + z * b.z;
}

class _View {
  late final _Point eye, right, down, forward;

  // The eye drifts continuously, even through a turn. Neither the orbit nor
  // the push/pull starts over when a new lyric becomes active.
  _View(_Point target, double seconds) {
    final angles = _Point(8 * math.sin(.47 * seconds + .8),
        5 * math.cos(.39 * seconds), 2.5 * math.sin(.61 * seconds));
    final rotation = Matrix4.identity()
      ..rotateY(angles.x * math.pi / 180)
      ..rotateX(-angles.y * math.pi / 180)
      ..rotateZ(angles.z * math.pi / 180);
    final m = rotation.storage;
    right = _Point(m[0], m[1], m[2]);
    down = _Point(m[4], m[5], m[6]);
    forward = _Point(m[8], m[9], m[10]);
    final distance =
        850 + 55 * math.cos(.68 * seconds) + 24 * math.cos(.37 * seconds);
    final x = 64 * math.sin(.54 * seconds - .8);
    final y = 43 * math.sin(.66 * seconds + .5);
    eye = target - _rotate(_Point(x, y, _focal) * (distance / _focal));
  }

  _Point _rotate(_Point p) => right * p.x + down * p.y + forward * p.z;
  _Point world(_Point p) => eye + _rotate(p);
  _Point local(_Point p) {
    final v = p - eye;
    return _Point(right.dot(v), down.dot(v), forward.dot(v));
  }
}

/// One viewpoint drives both paragraphs, their hit regions and the optional
/// lines. Only the two planes adjacent to a turn can be visible.
class LyricCameraFrame {
  final _Plane _from;
  final _Plane? _to;
  final double _t, _travel;
  // +1 is beyond the right edge, 0 is reading, -1 is beyond the left edge.
  final double _flight;
  final _View _view;
  LyricCameraFrame._(
      this._from, this._to, this._t, double seconds, this._travel,
      [this._flight = 0])
      : _view = _View(
            _to == null
                ? _from.origin
                : _from.origin + (_to.origin - _from.origin) * _smooth(_t),
            seconds);

  int get first => _from.index;
  int? get second => _to?.index;
  bool contains(int index) => first == index || second == index;
  bool get textOffscreen => _flight.abs() == 1;
  double get entrance => 1 - math.max(0.0, _flight);

  Matrix4 projection(
      int i, Size viewport, Offset anchor, Rect paragraph, EdgeInsets insets) {
    final size = Size(viewport.width, viewport.height - insets.vertical);
    final p = _view.local((i == first ? _from : _to!).origin);
    final r = _view.right, d = _view.down, f = _view.forward;
    final unit = size.width / 1000;
    // Leave room for camera travel on long lines, translations and short
    // viewports. Scale the whole paragraph without changing its wrapping.
    final fit = math.min(
        1.0,
        math.min(.72 * size.width / math.max(1, paragraph.width),
            .58 * size.height / math.max(1, paragraph.height)));
    final plane = Matrix4.identity()
      ..setEntry(0, 0, r.x * fit)
      ..setEntry(0, 1, r.y * fit)
      ..setEntry(1, 0, d.x * fit)
      ..setEntry(1, 1, d.y * fit)
      ..setEntry(0, 3, p.x * unit)
      ..setEntry(1, 3, p.y * math.min(size.height / 560, unit * 1.4))
      ..setEntry(3, 0, f.x * fit / (_focal * unit))
      ..setEntry(3, 1, f.y * fit / (_focal * unit))
      ..setEntry(3, 3, math.max(200, p.z) / _focal);
    final bounds = MatrixUtils.transformRect(plane, paragraph.shift(-anchor));
    final center = bounds.center;
    final scale = math.min(1.0,
        .94 * math.min(size.width / bounds.width, size.height / bounds.height));

    // Follow the camera's heading. In portrait, stagger a sideways pass
    // vertically so two long lines don't shrink to half the screen width.
    final to = _to;
    final delta = to == null ? const _Point(0, 0, 0) : to.origin - _from.origin;
    final sideways = delta.x.abs() > 1.5 * delta.y.abs();
    final horizontal = sideways && size.width > size.height && _travel > .5;
    final extent = horizontal ? size.width : size.height;
    final length = horizontal ? bounds.width : bounds.height;
    final away = i == first ? _t : 1 - _t;
    final split = _smooth(2 * away);
    final fitBoth = math.min(scale, .46 * extent / length);
    final zoom =
        (scale + (fitBoth - scale) * split) * (1 - .12 * _flight.abs());

    double place(bool x, double pivot, double mid, double span, double limit) {
      // Ease the reading position into the available margin.
      final margin = (limit - span * zoom) / 2;
      final offset = pivot + mid * zoom - limit / 2;
      final excess = math.max(0.0, offset.abs() - margin * 2 / 3);
      var position =
          offset - offset.sign * excess * excess / (margin / 3 + excess);
      if (to == null) {
        if (x && _flight != 0) {
          final edge = _flight.sign * (.54 * limit + span * zoom / 2);
          position += (edge - position) * _flight.abs();
        }
        return limit / 2 + position - mid * zoom;
      }
      final direction = x ? delta.x : delta.y;
      final side = (direction < 0 ? -1 : 1) * (i == first ? -1 : 1);
      if (x == horizontal) {
        // By the timestamp each paragraph has its own half. Continue the
        // same move until even its trailing edge has left the viewport.
        final progress = _smooth(away);
        final half = fitBoth * span / 2;
        final full = progress * (half + .54 * limit * progress);
        // On quick syllables keep both reading positions closer to the
        // anchor. Most of the travel happens outside the active cue.
        final compact = half * split + .54 * limit * _smooth(2 * away - 1);
        position = position * (1 - split) +
            side * (compact + (full - compact) * _travel);
        // Only the departing or approaching neighbor crosses the controls.
        // At the timestamp both paragraphs still fit in the reading area.
        if (!x) {
          final inset = side < 0 ? insets.top : insets.bottom;
          position += side * inset * _smooth(2 * away - 1);
        }
      } else if (sideways && x) {
        // Keep the diagonal heading as the paragraph crosses the edge.
        final edge = side * (.54 * limit + span * zoom / 2);
        position += (edge - position) * _smooth(2 * away - 1) * _travel;
      }
      return limit / 2 + position - mid * zoom;
    }

    return Matrix4.diagonal3Values(zoom, zoom, 1)
      ..setEntry(
          0, 3, place(true, anchor.dx, center.dx, bounds.width, size.width))
      ..setEntry(
          1,
          3,
          insets.top +
              place(false, anchor.dy - insets.top, center.dy, bounds.height,
                  size.height))
      ..multiply(plane)
      ..multiply(Matrix4.translationValues(-anchor.dx, -anchor.dy, 0));
  }

  void paintLines(Canvas canvas, Size size, LyricCamera camera, Color textColor,
      double reveal) {
    final color = camera.lineColor ?? textColor;
    final alpha = colorOpacity(color) * camera.lineOpacity;
    final paint = Paint();
    final unit = math.min(size.width, 800.0) / 1000;
    Offset project(_Point v) => Offset(
        size.width * (.5 + _focal * v.x / v.z / 1000),
        size.height * (.5 + _focal * v.y / v.z / 560));

    void draw(_Plane plane, double opacity) {
      if (opacity <= 0) return;
      for (var i = 0; i < plane.lines.length; i++) {
        final line = plane.lines[i];
        var a = _view.local(line.a), b = _view.local(line.b);
        var strength = alpha * opacity;
        if (reveal < 1) {
          // Lead with the lit stroke. Grow in world space from the light
          // so it stays attached even as the camera changes perspective.
          final delay = .08 * i;
          final progress = (reveal - delay) / (1 - delay);
          if (progress <= 0) continue;
          final origin = _view.local(line.light);
          final reach = progress * progress;
          a = origin + (a - origin) * reach;
          b = origin + (b - origin) * reach;
          strength *= _smooth(progress * 1.5);
        }
        // Clip at the near plane before dividing by depth. A long line
        // can still cross the viewport after one end passes the camera.
        const near = 85.0;
        if (a.z < near && b.z < near) continue;
        if (a.z < near) a = a + (b - a) * ((near - a.z) / (b.z - a.z));
        if (b.z < near) b = b + (a - b) * ((near - b.z) / (a.z - b.z));
        final distance = (a.z + b.z) / 2;
        final intensity = strength * _smooth((distance - near) / 180);
        final width =
            (line.width * unit * line.depth / distance).clamp(.7, 4.0) *
                camera.lineWidthFactor;
        paint
          ..strokeWidth = width
          ..color =
              colorWithOpacity(color, intensity * (line.width > 3 ? .46 : .3));
        canvas.drawLine(project(a), project(b), paint);
        // A small point of light on the nearest stroke makes its parallax
        // visible even when the camera travels parallel to the line.
        if (camera.showLineLights && line.width > 3) {
          final light = _view.local(line.light);
          if (light.z < near) continue;
          final center = project(light);
          final radius = 1 + width * .8;
          canvas.drawCircle(center, radius * 3,
              paint..color = colorWithOpacity(color, intensity * .1));
          canvas.drawCircle(center, radius,
              paint..color = colorWithOpacity(color, intensity));
        }
      }
    }

    draw(_from, 1 - _smooth((_t - .34) / .3));
    if (_to != null) draw(_to!, _smooth((_t - .14) / .39));
  }
}

class _Line {
  final _Point a, b, light;
  final double depth, width;
  _Line(this.a, this.b, this.light, this.depth, this.width);
}

// Compose at the midpoint of each shot, then unproject once to world space.
// Each stroke is nearer the lens than the text, so it sweeps by faster.
List<_Line> _linesFor(_Plane plane) {
  final mid = plane.start < LyricCameraShot._minShot
      ? 0.0
      : (plane.start + plane.end) / (2 * Duration.microsecondsPerSecond);
  final ref = _View(plane.origin, mid);

  // Place the three strokes around an ellipse. Each has its own tilt and
  // distance from the eye, so nearby cues keep a similar composition.
  _Line line(double angle, double tilt, double z, double width) {
    final x = 420 * math.cos(angle), y = 235 * math.sin(angle);
    final dx = -math.sin(angle + tilt), dy = .56 * math.cos(angle + tilt);
    const reach = 1800.0, slope = .105;
    _Point point(double t) => ref.world(
        _Point(x + t * dx, y + t * dy, _focal) * ((z + t * slope) / _focal));
    final start = point(-reach), end = point(reach);
    // Interpolate in world space so the light projects to the midpoint.
    final light = start + (end - start) * ((z - reach * slope) / (2 * z));
    return _Line(start, end, light, z, width);
  }

  final phase = .23 * mid + .6 * math.sin(.4 * mid);
  return [
    line(phase, .48, 540, 4.2),
    line(phase + 2.2, -.4, 675, 1.6),
    line(phase + 4.1, .32, 625, 2.4),
  ];
}
