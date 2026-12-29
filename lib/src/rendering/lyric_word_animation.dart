import 'package:flutter/scheduler.dart';

import '../preset/lyric_effects.dart';
import 'lyric_layout.dart';
import 'lyric_word_layout.dart';
import 'lyric_word_motion.dart';
import 'lyric_word_raster.dart';
import 'resolved_preset.dart';

/// Most float effects run on a display clock. Mist instead samples playback,
/// so it never needs an independent ticker while the player is paused.
class LyricWordAnimation {
  final cache = LyricWordRasterCache();
  late final Ticker _ticker;
  int? _checkedNext;
  Duration _elapsed = Duration.zero;
  Duration _base = Duration.zero;
  late ResolvedPreset _style;
  bool _enabled = false;

  LyricWordAnimation(
      TickerProvider vsync, VoidCallback prepare, VoidCallback repaint) {
    _ticker = vsync.createTicker((elapsed) {
      _elapsed = _base + elapsed;
      if (elapsed > Duration.zero) prepare();
      repaint();
    });
  }

  void configure(ResolvedPreset style, {required bool animate}) {
    _style = style;
    final effects = style.preset.motion.wordEffects;
    _enabled = animate &&
        effects.floatAmplitude > 0 &&
        effects.floatPeriod > Duration.zero &&
        (effects.floatMode == LyricFloatMode.all ||
            style.preset.effects.highlight.enabled);
  }

  bool get enabled => _enabled;

  void sync(bool running) {
    if (running == _ticker.isActive) return;
    if (running) {
      _base = _elapsed;
      _ticker.start();
    } else {
      _ticker.stop();
    }
  }

  void invalidate({bool clearCache = false}) {
    _checkedNext = null;
    if (clearCache) cache.clear();
  }

  void prepareNext(LyricLayout current, int next) {
    if (_checkedNext == next) return;
    final preset = _style.preset;
    _checkedNext = next;
    if (!current.fixed ||
        !current.contains(next) ||
        !preset.effects.highlight.enabled ||
        preset.effects.highlight.gradient != null ||
        !cache.supported) {
      return;
    }
    final source = current.metric(next).line;
    // Keep short lines and unbounded input lazy. UTF-16 length is a cheap
    // work estimate, not a grapheme boundary.
    const limit = 256;
    if (source.text.length < 24 ||
        source.text.length > limit ||
        (source.translation?.length ?? 0) > limit ||
        (source.words?.length ?? 0) > limit ||
        (current.contains(next + 1) &&
            current.metric(next + 1).line.start == source.start)) {
      return;
    }
    final line = current.wordLine(next, true);
    // Put shaping and atlas recording on separate frames. A change of target
    // or layout between them automatically picks up the new line.
    if (!line.charactersReady) {
      line.characters;
      _checkedNext = null;
      return;
    }
    cache.get(line, _style.devicePixelRatio,
        transition: preset.motion.lineTransition);
  }

  double lift(int line, int character, LyricWordLine? words, double activity,
      Duration position) {
    if (!_enabled || activity <= 0) return 0;
    final preset = _style.preset;
    var amount = 1.0;
    if (preset.motion.wordEffects.floatMode == LyricFloatMode.highlighted) {
      if (words == null || character >= words.characters.length) return 0;
      amount = words.segments.isEmpty
          ? 1
          : words.characters[character].highlightProgress(
              position, preset.effects.highlight.tailFadeWidth);
      if (amount == 0) return 0;
    }
    final wave =
        _style.mist?.wave(position, preset.motion.wordEffects, character) ??
            lyricCharacterFloat(_elapsed, preset.motion.wordEffects.floatPeriod,
                preset.motion.wordEffects.floatStagger, character, line);
    return preset.motion.wordEffects.floatAmplitude * activity * amount * wave;
  }

  void dispose() {
    _ticker.dispose();
    cache.clear();
  }
}
