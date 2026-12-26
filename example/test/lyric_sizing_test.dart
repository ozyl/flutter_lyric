// @dart=3.8

import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric_example/demo_presets.dart';
import 'package:flutter_lyric_example/lyric_sizing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Mist fits six full-width characters on portrait phones', () {
    for (final width in [320.0, 390.0, 430.0]) {
      final fitted = fitLyricText(
        LyricPresets.mist,
        Size(width, 560),
        mist: true,
      );
      final available = width - fitted.padding.horizontal;
      expect((available / fitted.activeTextStyle.fontSize!).floor(), 6);
    }
  });

  test('narrow or short lyric panes keep the original sizes', () {
    for (final size in const [
      Size(390, 844),
      Size(520, 1000),
      Size(1440, 360),
      Size(844, 260),
    ]) {
      expect(fitLyricText(spatialPreset, size), same(spatialPreset));
    }
  });

  test('a large pane scales explicit sizes and preserves inheritance', () {
    final fitted = fitLyricText(spatialPreset, const Size(1200, 700));
    expect(
      fitted.activeTextStyle,
      spatialPreset.activeTextStyle.copyWith(fontSize: 48),
    );
    expect(fitted.textStyle.fontSize, 21);
    expect(fitted.translationTextStyle.fontSize, 21);
    expect(fitted.activeTranslationTextStyle.fontSize, isNull);
    expect(spatialPreset.activeTextStyle.fontSize, 32);
  });

  test('both dimensions limit growth and very large panes cap at 1.6×', () {
    const preset = LyricPreset(
      activeTranslationTextStyle: TextStyle(fontSize: 20),
    );
    double? size(double width, double height) => fitLyricText(
      preset,
      Size(width, height),
    ).activeTranslationTextStyle.fontSize;

    expect(size(860, 900), 25);
    expect(size(1600, 530), 25);
    expect(size(3840, 2160), 32);
  });
}
