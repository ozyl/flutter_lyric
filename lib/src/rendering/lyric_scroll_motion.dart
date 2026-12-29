import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/widgets.dart';

import '../preset/lyric_effects.dart';
import '../preset/lyric_preset.dart';

/// Owns the three scroll clocks and any residual row displacement. A new
/// move, a gesture and disposal all complete the same pending travel future.
class LyricScrollMotion {
  final ScrollController controller = ScrollController();
  final VoidCallback onFrame;
  late final AnimationController _travel;
  late final AnimationController _wave;
  late final AnimationController _settle;
  final Map<int, double> _residual = {};
  double _travelFrom = 0;
  double _travelTo = 0;
  LyricAnimation _travelSpec = const LyricAnimation(duration: Duration.zero);
  int _travelOrigin = 0;
  int _waveOrigin = 0;
  Completer<void>? _travelDone;
  late LyricPreset _preset;
  bool _animate = false;
  int _jumpDepth = 0;

  LyricScrollMotion(TickerProvider vsync, this.onFrame) {
    _travel = AnimationController(vsync: vsync, value: 1)
      ..addListener(_travelTick)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _completeMove();
      });
    _wave = AnimationController(vsync: vsync, value: 1)..addListener(onFrame);
    _settle = AnimationController(vsync: vsync, value: 1)..addListener(onFrame);
  }

  bool get programmatic => _travelDone != null || _jumpDepth > 0;
  bool get isMoving =>
      _travel.isAnimating || _wave.isAnimating || _settle.isAnimating;

  void configure(LyricPreset preset, {required bool animate}) {
    _preset = preset;
    _animate = animate;
  }

  double _delay(int index, int origin) => math
      .min(
          (index - origin).abs() *
              _preset.motion.lineMotion.delay.inMicroseconds,
          _preset.motion.lineMotion.maxDelay.inMicroseconds)
      .toDouble();

  double _travelPosition(double delay) {
    final duration = _travelSpec.duration.inMicroseconds;
    if (duration <= 0) return _travelTo;
    final elapsed = _travel.value * (_travel.duration?.inMicroseconds ?? 0);
    final t = ((elapsed - delay) / duration).clamp(0.0, 1.0);
    return _travelFrom +
        (_travelTo - _travelFrom) * _travelSpec.curve.transform(t);
  }

  double displacement(int index, double scrollY) {
    var result = 0.0;
    if (_travelDone != null) {
      result += (scrollY - _travelPosition(_delay(index, _travelOrigin))).clamp(
          -_preset.motion.lineMotion.maxLag, _preset.motion.lineMotion.maxLag);
    }
    result += (_residual[index] ?? 0) *
        (1 - Curves.easeOutCubic.transform(_settle.value));
    if (_wave.value < 1 &&
        _preset.motion.lineMotion.waveDuration > Duration.zero) {
      final elapsed = _wave.value * (_wave.duration?.inMicroseconds ?? 0);
      final t = ((elapsed - _delay(index, _waveOrigin)) /
              _preset.motion.lineMotion.waveDuration.inMicroseconds)
          .clamp(0.0, 1.0);
      result += math.sin(t * math.pi * 2) *
          math.pow(1 - t, 2) *
          _preset.motion.lineMotion.waveAmplitude /
          (1 + (index - _waveOrigin).abs() * .12);
    }
    // Retargeted residuals must stay inside the finite culling margin even
    // when callers repeatedly seek with unusually long settling durations.
    final limit = 2 *
        (_preset.motion.lineMotion.maxLag +
            _preset.motion.lineMotion.waveAmplitude);
    return result.clamp(-limit, limit);
  }

  void capture(Iterable<int> indices, double scrollY) {
    final positions = <int, double>{};
    if (_travelDone != null || _wave.value < 1 || _residual.isNotEmpty) {
      for (final index in indices) {
        final delta = displacement(index, scrollY);
        if (delta.abs() > .0001) positions[index] = delta;
      }
    }
    _travel.stop();
    _completeMove();
    _wave.value = 1;
    _residual
      ..clear()
      ..addAll(positions);
    final duration = _preset.motion.lineTransition.enterDuration;
    if (positions.isNotEmpty && _animate && duration > Duration.zero) {
      _settle.duration = duration;
      _settle.forward(from: 0);
    } else {
      _settle.value = 1;
    }
  }

  void startWave(int index) {
    if (!_animate ||
        _preset.motion.lineMotion.waveDuration == Duration.zero ||
        _preset.motion.lineMotion.waveAmplitude == 0) {
      return;
    }
    _waveOrigin = index;
    _wave.duration = _preset.motion.lineMotion.waveDuration +
        _preset.motion.lineMotion.maxDelay;
    _wave.forward(from: 0);
  }

  // jumpTo notifies position listeners before sending scroll notifications.
  // A selection callback can cancel travel or start another jump in between.
  // The outer jump remains programmatic until its notifications finish.
  void _jumpTo(ScrollPosition position, double target) {
    _jumpDepth++;
    try {
      position.jumpTo(target);
    } finally {
      _jumpDepth--;
    }
  }

  // Preserve elapsed time when layout moves a requested lyric mid-scroll.
  void retarget(double target) {
    if (_travelDone != null) _travelTo = target;
  }

  void _travelTick() {
    if (_travelDone == null || !controller.hasClients) {
      return;
    }
    final position = controller.position;
    final target = _travelPosition(0)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    if (position.pixels != target) _jumpTo(position, target);
    onFrame();
  }

  Future<void> moveTo(double target,
      {required Iterable<int> candidates,
      required bool animate,
      required int origin,
      required double viewportHeight}) async {
    if (!controller.hasClients) return;
    final position = controller.position;
    capture(candidates, position.pixels);
    target = target
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    final distance = (target - position.pixels).abs();
    final animation = _preset.motion.scrollAnimation.resolve(distance);
    if (animation.duration.isNegative) {
      throw ArgumentError('Scroll duration must be non-negative.');
    }
    _travelOrigin = origin;
    // Traversing more than a viewport compresses distant rows into the same
    // short stagger. Jump instead, discarding the interrupted motion's lag.
    if (!animate ||
        !_animate ||
        (_preset.motion.jumpScrollThreshold != null &&
            distance > viewportHeight * _preset.motion.jumpScrollThreshold!) ||
        animation.duration == Duration.zero) {
      _residual.clear();
      _settle.value = 1;
      _jumpTo(position, target);
      onFrame();
      return;
    }
    startWave(_travelOrigin);
    _travelFrom = position.pixels;
    _travelTo = target;
    _travelSpec = animation;
    _travel.duration = animation.duration + _preset.motion.lineMotion.maxDelay;
    final done = Completer<void>();
    _travelDone = done;
    // Completion is shared with cancellation through _travelDone.
    // ignore: unawaited_futures
    _travel.forward(from: 0);
    await done.future;
  }

  void _completeMove() {
    final done = _travelDone;
    _travelDone = null;
    if (done != null && !done.isCompleted) done.complete();
  }

  void finish() {
    _travel.stop();
    _completeMove();
    _wave.value = 1;
    _settle.value = 1;
    _residual.clear();
  }

  void dispose() {
    _completeMove();
    _travel.dispose();
    _wave.dispose();
    _settle.dispose();
    controller.dispose();
  }
}
