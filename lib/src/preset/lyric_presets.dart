import 'package:flutter/widgets.dart';
import 'lyric_effects.dart';
import 'lyric_countdown.dart';
import 'lyric_preset.dart';
import 'lyric_line_transitions.dart';

/// Complete lyric styles for dark surfaces, shared with the example studio.
///
/// Customize any style with [LyricPreset.copyWith]. Backgrounds, audio playback
/// and selection controls belong to the application, not the preset.
abstract class LyricPresets {
  /// Aurora / 极光: centered text with a mint-to-lilac word highlight.
  ///
  /// A short size transition keeps the centered text on its vertical path.
  /// This is also the default when neither a view nor a scope sets a preset.
  static const LyricPreset aurora = LyricPreset(
    countdown: LyricCountdown(
        direction: LyricCountdownDirection.rightToLeft,
        dotSize: 8,
        dotSpacing: 12,
        height: 28,
        spacing: 26,
        color: Color(0xFF90E9EE),
        breathDuration: Duration(milliseconds: 1600)),
    text: LyricTextConfig(
      textStyle:
          TextStyle(fontSize: 23, color: Color(0x66FFFFFF), height: 1.35),
      activeTextStyle: TextStyle(
          fontSize: 28,
          color: Color(0x88FFFFFF),
          fontWeight: FontWeight.w600,
          height: 1.35),
      translationTextStyle:
          TextStyle(fontSize: 12, color: Color(0x66FFFFFF), height: 1.5),
      activeTranslationTextStyle:
          TextStyle(fontSize: 13, color: Color(0xCCFFFFFF), height: 1.5),
      selectedTextColor: Color(0xFFFFFFFF),
      selectedTranslationTextColor: Color(0xFFFFFFFF),
    ),
    layout: LyricLayoutConfig(
      padding: EdgeInsets.symmetric(horizontal: 28),
      lineSpacing: 26,
      translationSpacing: 9,
      activeAnchor:
          LyricAnchor.fraction(.5, target: LyricAnchorTarget.mainText),
      selectionAnchor:
          LyricAnchor.fraction(.5, target: LyricAnchorTarget.mainText),
    ),
    effects: LyricEffectsConfig(
      highlight: LyricHighlight.gradient(
          LinearGradient(colors: [Color(0xFF80F4D4), Color(0xFFB3A1FF)]),
          tailFadeWidth: 42),
      edgeFade: LyricEdgeFade.fraction(top: .12, bottom: .2),
    ),
    motion: LyricMotionConfig(
      scrollAnimation:
          LyricScrollAnimation.fixed(duration: Duration(milliseconds: 550)),
      lineTransition: LyricLineTransitions.classic,
    ),
  );

  /// Fixed wrapping, delayed row motion, distance blur and timed word lift.
  static const LyricPreset appleMusic = LyricPreset(
    countdown: LyricCountdown(
        direction: LyricCountdownDirection.rightToLeft,
        dotSize: 10,
        dotSpacing: 10,
        height: 32,
        spacing: 24,
        color: Color(0xFFFFFFFF),
        breathDuration: Duration(milliseconds: 1600)),
    layout: LyricLayoutConfig(
      layoutMode: LyricLayoutMode.fixed,
      textAlign: TextAlign.start,
      contentAlignment: LyricContentAlignment.start,
      padding: EdgeInsets.symmetric(horizontal: 24),
      lineSpacing: 24,
      translationSpacing: 8,
      activeAnchor:
          LyricAnchor.fraction(.38, target: LyricAnchorTarget.mainText),
      selectionAnchor:
          LyricAnchor.fraction(.38, target: LyricAnchorTarget.mainText),
    ),
    text: LyricTextConfig(
      translationInheritsTextStyle: false,
      textStyle: TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.w700,
          height: 1.25,
          color: Color(0x99FFFFFF)),
      activeTextStyle: TextStyle(),
      translationTextStyle: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w500,
          height: 1.4,
          color: Color(0xB3FFFFFF)),
    ),
    effects: LyricEffectsConfig(
      highlight: LyricHighlight.solid(Color(0xFFFFFFFF), tailFadeWidth: 16),
      edgeFade: LyricEdgeFade.fraction(top: .1, bottom: .15),
      distanceBlur: LyricDistanceBlur(maxSigma: 4, whenBrowsing: false),
    ),
    motion: LyricMotionConfig(
      scrollAnimation:
          LyricScrollAnimation.fixed(duration: Duration(milliseconds: 500)),
      lineTransition: LyricLineTransitions.appleMusic,
      lineMotion: LyricLineMotion(
          delay: Duration(milliseconds: 35),
          maxDelay: Duration(milliseconds: 140),
          waveDuration: Duration(milliseconds: 600),
          waveAmplitude: 12,
          maxLag: 64),
      wordEffects: LyricWordEffects(
          lift: 2,
          floatAmplitude: .5,
          floatStagger: Duration(milliseconds: 40),
          simulateTiming: true),
      jumpScrollThreshold: 1,
    ),
    interaction:
        LyricInteractionConfig(selectionSnapMode: LyricSelectionSnapMode.none),
  );

  /// Cinema / 银幕: one centered entry with warm highlighting and a subtitle.
  ///
  /// Supports wrapping and translation. Scrolling, edge fades and user
  /// interaction are off; entries dissolve through a soft focus pull.
  static const LyricPreset cinema = LyricPreset(
    countdown: LyricCountdown(
        direction: LyricCountdownDirection.rightToLeft,
        dotSize: 6,
        dotSpacing: 12,
        height: 32,
        spacing: 0,
        color: Color(0xFFE9D9B4),
        breathDuration: Duration(milliseconds: 1600)),
    displayMode: LyricDisplayMode.activeLine,
    text: LyricTextConfig(
      textStyle: TextStyle(fontSize: 14, color: Color(0xB3FFFFFF)),
      activeTextStyle: TextStyle(
          fontSize: 32,
          color: Color(0x80FFFFFF),
          fontWeight: FontWeight.w500,
          height: 1.5),
      translationTextStyle: TextStyle(fontSize: 14, color: Color(0x99FFFFFF)),
      activeTranslationTextStyle: TextStyle(color: Color(0xFFFFFFFF)),
    ),
    layout: LyricLayoutConfig(
      padding: EdgeInsets.symmetric(horizontal: 28),
      translationSpacing: 18,
      lineSpacing: 0,
    ),
    effects: LyricEffectsConfig(
      highlight: LyricHighlight.solid(Color(0xFFE9D9B4), tailFadeWidth: 36),
      edgeFade: LyricEdgeFade.none(),
    ),
    motion: LyricMotionConfig(
      scrollAnimation: LyricScrollAnimation.none(),
      lineTransition: LyricLineTransitions.cinematic,
    ),
    interaction: LyricInteractionConfig(
      interactive: false,
      selectionSnapMode: LyricSelectionSnapMode.none,
      resumeDelay: null,
    ),
  );
}
