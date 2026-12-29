import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../preset/lyric_effects.dart';
import '../preset/lyric_preset.dart';
import 'lyric_layout.dart';

/// Live inputs for row transitions. Reading [baseRect] must not request a
/// visual state, because a custom transition may ask for its own geometry.
abstract class LyricTransitionHost {
  LyricPreset get preset;
  Size get size;
  LyricLayout? get layout;
  LyricLayout? layoutFor(int index);
  Iterable<int> get visibleIndices;
  Rect baseRect(int index);

  bool get following;
  int? get selectedIndex;
  bool get hasCountdown;
  int? get countdownNextIndex;
  bool get activeOnly;
  bool get animateTransitions;
  bool get uniformActivity;
}

/// Tracks playback transitions separately from browsing focus. Owns an
/// outgoing paragraph from [captureExit] until expiration or [takeOutgoing].
class LyricTransitions {
  final LyricTransitionHost _host;
  final VoidCallback _onFrame;
  final VoidCallback _present;
  late final AnimationController _transition;
  late final AnimationController _focusAnimation;
  final Map<int, LyricLineVisualState> _stateFrom = {};
  final Map<int, LyricLineVisualState> _frameStates = {};
  final Map<int, _OutgoingLine> _outgoing = {};
  final Map<int, Duration> _exitPositions = {};
  int _active;
  int _previousActive = -1;
  double _focusFrom;
  double _focusTo;

  LyricTransitions(
    this._host, {
    required TickerProvider vsync,
    required int initialActive,
    required VoidCallback onFrame,
    required VoidCallback repaint,
    required VoidCallback present,
  })  : _active = initialActive,
        _focusFrom = math.max(0, initialActive).toDouble(),
        _focusTo = math.max(0, initialActive).toDouble(),
        _onFrame = onFrame,
        _present = present {
    _transition = AnimationController(vsync: vsync, value: 1)
      ..addListener(advanceFrame);
    _focusAnimation = AnimationController(vsync: vsync, value: 1)
      ..addListener(repaint);
  }

  LyricLineTransition get _spec => _host.preset.motion.lineTransition;
  int get activeIndex => _active;
  bool get isAnimating =>
      _transition.isAnimating || _focusAnimation.isAnimating;
  bool get isComplete => _transition.value == 1;
  bool get _rollsLine =>
      _host.activeOnly &&
      _host.preset.effects.edgeTransform.cylinderCurvature > 0;
  bool get retainsOutgoing =>
      _rollsLine || _spec.resolver != null || _spec.state(false).opacity < 1;
  bool get hasOutgoing => _outgoing.isNotEmpty;
  Iterable<int> get outgoingIndices => _outgoing.keys;
  LyricLayout? get firstOutgoingLayout =>
      hasOutgoing ? _outgoing.values.first.layout : null;
  LyricLayout? outgoingLayout(int index) => _outgoing[index]?.layout;
  LyricLayout? takeOutgoing(int index) => _outgoing.remove(index)?.layout;

  // Keep the direction even if the shorter exit has already finished.
  int? rollPeer(int index) {
    if (isComplete || !_rollsLine || !_enabled) return null;
    if (index != _active) return _active;
    return _previousActive;
  }

  Duration positionFor(int index, Duration current) =>
      index == _active ? current : _exitPositions[index] ?? current;

  /// Coalesce updates before the first layout of a document.
  void resetActive(int index) {
    _active = index;
    _focusFrom = _focusTo = _playbackFocus;
    clearFrame();
  }

  /// Countdown dots immediately replace both sides of a single-line fade.
  void enterCountdown() {
    _active = -1;
    _transition.value = 1;
    retargetFocus();
  }

  /// Capture a disappearing row at its last painted position. Returns true
  /// if ownership of the active-only layout transfers to this transition.
  bool captureExit(int next, Duration previousPosition) {
    if (_active < 0 || !_enabled || _outgoing.containsKey(_active)) {
      return false;
    }
    _exitPositions[_active] = previousPosition;
    final current = _host.layout;
    if (!_host.activeOnly ||
        current == null ||
        !current.contains(_active) ||
        _spec.exitDuration == Duration.zero ||
        !retainsOutgoing) {
      return false;
    }
    _outgoing[_active] = _OutgoingLine(current, visualState(_active), next);
    return true;
  }

  // A roll only has two faces. Reclaim the destination during layout on
  // reversal. If a seek skips past both, keep the more visible face so
  // seeking again before the entrance is visible can't leave a blank frame.
  int _rollOrigin(int next, Map<int, LyricLineVisualState> states) {
    int? origin;
    for (final index in _outgoing.keys) {
      if (index == next) continue;
      if (origin == null ||
          visualState(index).activity > visualState(origin).activity) {
        origin = index;
      }
    }
    _outgoing.removeWhere((index, line) {
      if (index == next || index == origin) return false;
      line.layout.dispose();
      _exitPositions.remove(index);
      return true;
    });
    if (origin != null && origin != _active) {
      // Retarget the incoming face in place instead of restarting the old
      // lyric at full brightness on every seek.
      final line = _outgoing[origin]!;
      _outgoing[origin] = _OutgoingLine(line.layout, visualState(origin), next);
      final incoming = states[_active];
      if (incoming != null && next >= 0) {
        states.putIfAbsent(next, () => incoming);
      }
    }
    return origin ?? _active;
  }

  void clearFrame() => _frameStates.clear();

  /// Shared by row transitions and externally driven travel, wave and settle.
  void advanceFrame() {
    clearFrame();
    final complete = isComplete;
    if (complete) {
      _stateFrom.clear();
      _exitPositions.clear();
    }
    if (_outgoing.isNotEmpty) {
      // Restarting the entrance must not restart older exits. Use the frame
      // clock, not song time, so seeks in either direction age them equally.
      final binding = SchedulerBinding.instance;
      // Like Ticker.start, defer a post-frame seek to the next frame.
      final phase = binding.schedulerPhase;
      final now = phase == SchedulerPhase.idle ||
              phase == SchedulerPhase.postFrameCallbacks
          ? null
          : binding.currentFrameTimeStamp;
      _outgoing.removeWhere((index, line) {
        if (!complete) {
          if (now == null || index == _active) return false;
          line.startedAt ??= now;
          line.elapsed = now - line.startedAt!;
          if (line.elapsed < _spec.exitDuration) return false;
        }
        line.layout.dispose();
        _stateFrom.remove(index);
        _exitPositions.remove(index);
        return true;
      });
      if (_outgoing.isEmpty) _present();
    }
    _onFrame();
  }

  void finish() {
    // Setting the value synchronously drops outgoing paragraphs via advanceFrame.
    _transition.value = 1;
    _focusAnimation.value = 1;
    clearFrame();
  }

  void dispose() {
    _transition.dispose();
    _focusAnimation.dispose();
    for (final line in _outgoing.values) {
      line.layout.dispose();
    }
    _outgoing.clear();
    _stateFrom.clear();
    _exitPositions.clear();
    clearFrame();
  }

  LyricLineVisualState visualState(int index) =>
      _frameStates.putIfAbsent(index, () {
        final state = _resolveVisualState(index);
        if (!_host.hasCountdown) return state;
        // Preview the next spatial paragraph at reading size without
        // triggering highlighting, word motion or the preset's exit fade.
        if (_host.preset.hasCamera) return const LyricLineVisualState();
        // Dots take focus immediately; preserve offsets for continuous reflow.
        final inactive = _spec.state(false);
        return LyricLineVisualState(
          offset: state.offset,
          scale: inactive.scale,
          opacity: inactive.opacity,
          blurSigma: inactive.blurSigma,
          activity: 0,
        );
      });

  LyricLineVisualState _resolveVisualState(int index) {
    if (_host.uniformActivity) return const LyricLineVisualState(activity: 1);
    final transition = _spec;
    final entering = index == _active;
    final exit = entering ? null : _outgoing[index];
    final target = transition.state(entering);
    final from = exit?.from ?? _stateFrom[index];
    if (from == null || from == target || isComplete) {
      return target;
    }
    final duration =
        entering ? transition.enterDuration : transition.exitDuration;
    final elapsed = exit?.elapsed.inMicroseconds ??
        _transition.value * (_transition.duration?.inMicroseconds ?? 0);
    final raw = duration == Duration.zero
        ? 1.0
        : (elapsed / duration.inMicroseconds).clamp(0.0, 1.0).toDouble();
    final progress = (entering ? transition.enterCurve : transition.exitCurve)
        .transform(raw);
    // Resolve exact endpoints ourselves, so custom output cannot break retargeting.
    if (raw == 0) return from;
    if (raw == 1) return target;
    // Other rows may need to settle a layout offset, but only rows whose
    // playback activity changes should run a custom entrance/exit path.
    final resolver =
        from.activity == target.activity ? null : transition.resolver;
    final result = resolver?.call(LyricLineTransitionContext(
            progress: progress,
            from: from,
            to: target,
            index: index,
            activeIndex: exit?.destination ?? _active,
            previousActiveIndex: exit == null ? _previousActive : index,
            entering: entering,
            lineRect: _host.baseRect(index),
            viewportSize: _host.size)) ??
        LyricLineVisualState.lerp(from, target, progress);
    if (!result.offset.dx.isFinite ||
        !result.offset.dy.isFinite ||
        !result.scale.isFinite ||
        result.scale <= 0 ||
        !result.opacity.isFinite ||
        !result.blurSigma.isFinite ||
        !result.activity.isFinite) {
      throw ArgumentError(
          'A lyric transition must return a finite visual state with positive scale.');
    }
    final bound = math.max(transition.displacementBound, from.offset.distance);
    final distance = result.offset.distance;
    return LyricLineVisualState(
        offset: distance > bound && distance > 0
            ? result.offset * (bound / distance)
            : result.offset,
        scale: result.scale
            .clamp(.0001, math.max(transition.scaleBound, from.scale))
            .toDouble(),
        opacity: result.opacity.clamp(0.0, 1.0).toDouble(),
        blurSigma: result.blurSigma
            .clamp(0.0, math.max(transition.blurBound, from.blurSigma))
            .toDouble(),
        activity: result.activity.clamp(0.0, 1.0).toDouble());
  }

  /// Sample interrupted rows before switching the active index. When the
  /// countdown alone changes, retain activity and animate only the reflow.
  void retarget({int? active}) {
    // A view that controls its own motion doesn't need intermediate row
    // states. Complete synchronously without sampling its visible paragraphs.
    final next = active ?? _active;
    final duration = _durationFor(next);
    if (!_enabled || duration == Duration.zero) {
      _previousActive = _active;
      _active = next;
      _transition.value = 1;
      retargetFocus();
      return;
    }
    final countdown = _host.countdownNextIndex;
    final activeOnly = _host.activeOnly;
    final indices = <int>{
      if (!activeOnly) ..._host.visibleIndices,
      if (!activeOnly && countdown != null) countdown,
      _active,
      if (active != null) active
    };
    final values = <int, LyricLineVisualState>{
      for (final i in indices)
        if (i >= 0 && _host.layoutFor(i) != null) i: visualState(i)
    };
    if (active != null) {
      _previousActive = _rollsLine ? _rollOrigin(active, values) : _active;
      _active = active;
      final current = _host.layout;
      if (!activeOnly && current != null) {
        values.updateAll((index, state) {
          // A mode change can temporarily leave a single-line layout and
          // unrelated fading rows attached until the next layout pass.
          if (!current.contains(index)) return state;
          var scale = state.scale;
          // Effect-based transitions carry their own scale. Measuring active
          // paragraphs here would eagerly shape every nearby inactive row.
          if (_spec.legacyScale) {
            final metric = current.metric(index);
            final before =
                index == _previousActive ? metric.activeHeight : metric.height;
            final after =
                index == _active ? metric.activeHeight : metric.height;
            if (after > 0) scale *= before / after;
          }
          final dy = current.lineTop(index, _previousActive) -
              current.lineTop(index, _active);
          return _adjust(state, dy, scale: scale);
        });
      }
      if (_active >= 0) values.putIfAbsent(_active, () => _spec.state(false));
    }
    _stateFrom
      ..clear()
      ..addAll(values);
    clearFrame();
    _exitPositions.removeWhere((index, _) =>
        !values.containsKey(index) && !_outgoing.containsKey(index));
    _transition.duration = duration;
    _transition.forward(from: 0);
    retargetFocus();
  }

  bool get _enabled => _host.animateTransitions && _spec.enabled;

  Duration _durationFor(int index) =>
      index >= 0 && _spec.enterDuration > _spec.exitDuration
          ? _spec.enterDuration
          : _spec.exitDuration;

  double get _playbackFocus {
    final next = _host.countdownNextIndex;
    if (next != null && _host.preset.hasCamera) return next.toDouble();
    return next == null ? math.max(0, _active).toDouble() : next - .5;
  }

  double get focus =>
      _focusFrom +
      (_focusTo - _focusFrom) *
          _spec.enterCurve.transform(_focusAnimation.value);

  void retargetFocus() {
    final target = _host.following
        ? _playbackFocus
        : _host.selectedIndex?.toDouble() ?? _playbackFocus;
    if (_focusTo == target) return;
    _focusFrom = focus;
    _focusTo = target;
    final duration = _durationFor(_active);
    if (!_enabled ||
        duration == Duration.zero ||
        (_host.preset.effects.distanceBlur.maxSigma == 0 &&
            _spec.blurBound == 0)) {
      _focusAnimation.value = 1;
    } else {
      _focusAnimation.duration = duration;
      _focusAnimation.forward(from: 0);
    }
  }

  double blurFor(int index) {
    final blur = _host.preset.effects.distanceBlur;
    final delta = (index - focus).abs();
    final distance = !_host.following && !blur.whenBrowsing
        ? 0.0
        : math.min(blur.maxSigma, delta * blur.sigmaPerLine);
    // Keep the browsed row readable without moving playback highlighting.
    final own = visualState(index).blurSigma *
        (_host.following ? 1 : delta.clamp(0.0, 1.0));
    return math.sqrt(distance * distance + own * own);
  }

  LyricLineVisualState _adjust(LyricLineVisualState state, double dy,
      {double? scale}) {
    if (dy == 0 && (scale == null || scale == state.scale)) return state;
    return LyricLineVisualState(
        offset: state.offset + Offset(0, dy),
        scale: scale ?? state.scale,
        opacity: state.opacity,
        blurSigma: state.blurSigma,
        activity: state.activity);
  }

  Map<int, double> captureReflow(LyricLayout old) => isComplete
      ? const <int, double>{}
      : <int, double>{
          for (final index in _stateFrom.keys)
            if (old.contains(index)) index: old.lineTop(index, _active),
        };

  /// Keep every captured row in place across insertion or removal of a gap.
  void applyReflow(LyricLayout layout, Map<int, double> previous) {
    if (previous.isEmpty) return;
    _stateFrom.updateAll((index, state) {
      final top = previous[index];
      return top == null
          ? state
          : _adjust(state, top - layout.lineTop(index, _active));
    });
    clearFrame();
  }

  void correctScroll(double correction) {
    _stateFrom.updateAll((_, state) => _adjust(state, correction));
    clearFrame();
  }

  /// Include bounds carried from an interrupted transition when culling.
  double get paintMargin {
    final preset = _host.preset;
    var scale = _spec.scaleBound;
    var displacement = 0.0;
    for (final state in _stateFrom.values) {
      scale = math.max(scale, state.scale);
      displacement = math.max(displacement, state.offset.distance);
    }
    return 3 * preset.motion.lineMotion.maxLag +
        3 * preset.motion.lineMotion.waveAmplitude +
        preset.motion.wordEffects.extent * scale +
        3 * preset.effects.distanceBlur.maxSigma * scale +
        _spec.displacementBound +
        3 * _spec.blurBound * scale +
        (scale > 1
            ? math.max(_host.size.height, _host.layout?.maxNormalHeight ?? 0) *
                (scale - 1)
            : 0) +
        displacement +
        4;
  }
}

class _OutgoingLine {
  final LyricLayout layout;
  final LyricLineVisualState from;
  final int destination;
  Duration? startedAt;
  Duration elapsed = Duration.zero;

  _OutgoingLine(this.layout, this.from, this.destination);
}
