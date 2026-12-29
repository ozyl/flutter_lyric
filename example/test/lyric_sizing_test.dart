// @dart=3.8

import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric_example/example_presets.dart';
import 'package:flutter_lyric_example/lyric_sizing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Mist fits six full-width characters on portrait phones', () {
    for (final width in [320.0, 390.0, 430.0]) {
      final fitted = fitLyricText(
        ExamplePresets.mist,
        Size(width, 560),
        mist: true,
      );
      final available = width - fitted.layout.padding.horizontal;
      expect((available / fitted.text.activeTextStyle.fontSize!).floor(), 6);
    }
  });

  test('narrow or short lyric panes keep the original sizes', () {
    for (final size in const [
      Size(390, 844),
      Size(520, 1000),
      Size(1440, 360),
      Size(844, 260),
    ]) {
      expect(
        fitLyricText(LyricPresets.cinema, size),
        same(LyricPresets.cinema),
      );
    }
  });

  test('a large pane scales explicit sizes and preserves inheritance', () {
    final fitted = fitLyricText(LyricPresets.cinema, const Size(1200, 700));
    expect(
      fitted.text.activeTextStyle,
      LyricPresets.cinema.text.activeTextStyle.copyWith(fontSize: 48),
    );
    expect(fitted.text.textStyle.fontSize, 21);
    expect(fitted.text.translationTextStyle.fontSize, 21);
    expect(fitted.text.activeTranslationTextStyle.fontSize, isNull);
    expect(LyricPresets.cinema.text.activeTextStyle.fontSize, 32);
  });

  test('both dimensions limit growth and very large panes cap at 1.6×', () {
    const preset = LyricPreset(
      text: LyricTextConfig(
        activeTranslationTextStyle: TextStyle(fontSize: 20),
      ),
    );
    double? size(double width, double height) => fitLyricText(
      preset,
      Size(width, height),
    ).text.activeTranslationTextStyle.fontSize;

    expect(size(860, 900), 25);
    expect(size(1600, 530), 25);
    expect(size(3840, 2160), 32);
  });
}
