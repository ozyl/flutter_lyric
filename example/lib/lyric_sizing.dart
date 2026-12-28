// @dart=3.8

import 'dart:math' as math;
import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/flutter_lyric.dart';

/// Scale the preview only. LyricView still applies the system text scale.
LyricPreset fitLyricText(LyricPreset preset, Size size) {
  // Grow from 1× at 520×360 to 1.5× at 1200×700, limited by the tighter axis.
  final growth = math.min((size.width - 520) / 1360, (size.height - 360) / 680);
  final factor = 1 + growth.clamp(0.0, .6);
  if (factor == 1) return preset;
  TextStyle scale(TextStyle style) {
    final fontSize = style.fontSize;
    return fontSize == null
        ? style
        : style.copyWith(fontSize: fontSize * factor);
  }

  return preset.copyWith(
    textStyle: scale(preset.textStyle),
    activeTextStyle: scale(preset.activeTextStyle),
    translationTextStyle: scale(preset.translationTextStyle),
    activeTranslationTextStyle: scale(preset.activeTranslationTextStyle),
  );
}
