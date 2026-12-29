// @dart=3.8

import 'dart:math' as math;
import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/flutter_lyric.dart';

/// Scale the preview only. LyricView still applies the system text scale.
LyricPreset fitLyricText(LyricPreset preset, Size size, {bool mist = false}) {
  // Grow from 1× at 520×360 to 1.5× at 1200×700, limited by the tighter axis.
  final growth = math.min((size.width - 520) / 1360, (size.height - 360) / 680);
  // Mist targets six CJK characters across a 400px phone. Scale in both
  // directions, leaving the renderer to fit unusually long paragraphs.
  final factor = mist && preset.displayMode == LyricDisplayMode.activeLine
      ? math.min((size.width - 48) / 352, size.height / 260).clamp(.5, 2.0)
      : 1 + growth.clamp(0.0, .6);
  if (factor == 1) return preset;
  TextStyle scale(TextStyle style) {
    final fontSize = style.fontSize;
    return fontSize == null
        ? style
        : style.copyWith(fontSize: fontSize * factor);
  }

  return preset.copyWith(
    text: preset.text.copyWith(
      textStyle: scale(preset.text.textStyle),
      activeTextStyle: scale(preset.text.activeTextStyle),
      translationTextStyle: scale(preset.text.translationTextStyle),
      activeTranslationTextStyle: scale(preset.text.activeTranslationTextStyle),
    ),
  );
}
