import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'lyric_effects.dart';

/// In a list, leave neighboring rows readable. A single-line view instead
/// samples the entire change from playback time, including the outgoing cue.
class MistTransition extends LyricLineTransition {
  const MistTransition({
    Duration enterDuration = const Duration(milliseconds: 780),
    Duration exitDuration = const Duration(milliseconds: 250),
    Curve enterCurve = Curves.linear,
    Curve exitCurve = Curves.linear,
  }) : super.custom(null,
            effects: const [
              LyricLineEffect.fade(.55),
              LyricLineEffect.blur(1.5)
            ],
            maxDisplacement: 0,
            maxBlurSigma: 8,
            enterDuration: enterDuration,
            exitDuration: exitDuration,
            enterCurve: enterCurve,
            exitCurve: exitCurve);

  @override
  MistTransition copyWith({
    Duration? enterDuration,
    Duration? exitDuration,
    Curve? enterCurve,
    Curve? exitCurve,
  }) =>
      MistTransition(
        enterDuration: enterDuration ?? this.enterDuration,
        exitDuration: exitDuration ?? this.exitDuration,
        enterCurve: enterCurve ?? this.enterCurve,
        exitCurve: exitCurve ?? this.exitCurve,
      );

  // The crest travels from the last character toward the first, continuing
  // across soft wraps. Sample the same clock as focus, including on seeks.
  double wave(Duration position, LyricWordEffects effects, int character) {
    final phase = position.inMicroseconds +
        character * effects.floatStagger.inMicroseconds;
    return math.sin(2 * math.pi * phase / effects.floatPeriod.inMicroseconds);
  }

  MistFrame sample(Duration position, Duration start, Duration? end) {
    final age = (position - start).inMicroseconds;
    final length = end == null ? null : (end - start).inMicroseconds;
    if (length != null && age >= length) return MistFrame.hidden;

    // A cue already present at the start of the track must also be legible
    // before playback starts. On short cues the letters stay sharp for
    // almost half the interval, even while the baselines finish settling.
    final enter = enterDuration.inMicroseconds;
    final exit = exitDuration.inMicroseconds;
    final arrival = length == null ? enter : math.min(enter, length * .62);
    if (start > Duration.zero && arrival > 0 && age < arrival) {
      final t = enterCurve.transform((age / arrival).clamp(0.0, 1.0));
      // Reveal in 310 ms, focus in 420 ms, then let the baselines settle.
      return MistFrame(
          LyricLineVisualState(
              opacity: _smooth(t * 780 / 310),
              blurSigma: maxBlurSigma * (1 - _smooth(t * 780 / 420)),
              activity: 1),
          1 - _smooth(t));
    }
    if (length != null) {
      final departure = math.min(exit, length * .21);
      final remaining = length - age;
      if (remaining < departure) {
        final t = _smooth(exitCurve.transform(1 - remaining / departure));
        return MistFrame(
            LyricLineVisualState(
                opacity: 1 - t, blurSigma: maxBlurSigma * t, activity: 1),
            0);
      }
    }
    return MistFrame.still;
  }
}

double _smooth(double value) {
  final t = value.clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

class MistFrame {
  final LyricLineVisualState visual;
  final double ripple;
  const MistFrame(this.visual, this.ripple);
  static const still = MistFrame(LyricLineVisualState(activity: 1), 0);
  static const hidden = MistFrame(LyricLineVisualState(opacity: 0), 0);
}
