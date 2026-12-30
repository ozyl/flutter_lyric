import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/flutter_lyric.dart';

/// Standalone styles for Lyric Studio. Copy this file or a single constant
/// into any app that uses flutter_lyric 5.
abstract final class ExamplePresets {
  /// Moss / 苔原: leading text, soft green highlighting and generous spacing.
  ///
  /// The main text of the active entry rests at 40% of the viewport height.
  static const LyricPreset moss = LyricPreset(
    countdown: LyricCountdown(
      direction: LyricCountdownDirection.rightToLeft,
      dotSize: 8,
      dotSpacing: 10,
      height: 30,
      spacing: 26,
      color: Color(0xFFD5EDAD),
      breathDuration: Duration(milliseconds: 1600),
    ),
    text: LyricTextConfig(
      textStyle: TextStyle(
        fontSize: 23,
        color: Color(0x66FFFFFF),
        height: 1.35,
      ),
      activeTextStyle: TextStyle(
        fontSize: 30,
        color: Color(0x88FFFFFF),
        fontWeight: FontWeight.w600,
        height: 1.35,
      ),
      translationTextStyle: TextStyle(
        fontSize: 12,
        color: Color(0x66FFFFFF),
        height: 1.5,
      ),
      activeTranslationTextStyle: TextStyle(
        fontSize: 13,
        color: Color(0xCCFFFFFF),
        height: 1.5,
      ),
      selectedTextColor: Color(0xFFFFFFFF),
      selectedTranslationTextColor: Color(0xFFFFFFFF),
    ),
    layout: LyricLayoutConfig(
      textAlign: TextAlign.start,
      contentAlignment: LyricContentAlignment.start,
      padding: EdgeInsets.symmetric(horizontal: 28),
      lineSpacing: 26,
      translationSpacing: 9,
      activeAnchor: LyricAnchor.fraction(
        .4,
        target: LyricAnchorTarget.mainText,
      ),
      selectionAnchor: LyricAnchor.fraction(
        .5,
        target: LyricAnchorTarget.mainText,
      ),
    ),
    effects: LyricEffectsConfig(
      highlight: LyricHighlight.solid(Color(0xFFD5EDAD), tailFadeWidth: 28),
      edgeFade: LyricEdgeFade.fraction(top: .12, bottom: .2),
    ),
    motion: LyricMotionConfig(
      scrollAnimation: LyricScrollAnimation.fixed(
        duration: Duration(milliseconds: 550),
      ),
      lineTransition: LyricLineTransitions.rise,
    ),
  );

  /// Cascade / 瀑布: staggered rows that settle in three distinct steps.
  static const LyricPreset cascade = LyricPreset(
    countdown: LyricCountdown(
      direction: LyricCountdownDirection.rightToLeft,
      dotSize: 8,
      dotSpacing: 10,
      height: 28,
      spacing: 28,
      color: Color(0xFF9BDCEB),
      breathDuration: Duration(milliseconds: 1200),
    ),
    layout: LyricLayoutConfig(
      layoutMode: LyricLayoutMode.fixed,
      textAlign: TextAlign.start,
      contentAlignment: LyricContentAlignment.start,
      padding: EdgeInsets.symmetric(horizontal: 28),
      lineSpacing: 28,
      translationSpacing: 9,
      activeAnchor: LyricAnchor.fraction(
        .38,
        target: LyricAnchorTarget.mainText,
      ),
    ),
    text: LyricTextConfig(
      textStyle: TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w600,
        height: 1.35,
        color: Color(0x80FFFFFF),
      ),
      activeTextStyle: TextStyle(),
      translationTextStyle: TextStyle(fontSize: 13, color: Color(0x99FFFFFF)),
    ),
    effects: LyricEffectsConfig(
      highlight: LyricHighlight.solid(Color(0xFF9BDCEB), tailFadeWidth: 28),
      edgeFade: LyricEdgeFade.fraction(top: .12, bottom: .2),
    ),
    motion: LyricMotionConfig(
      scrollAnimation: LyricScrollAnimation.fixed(
        duration: Duration(milliseconds: 700),
      ),
      lineTransition: LyricLineTransitions.step,
      lineMotion: LyricLineMotion(
        delay: Duration(milliseconds: 65),
        maxDelay: Duration(milliseconds: 260),
        maxLag: 90,
      ),
      jumpScrollThreshold: 1,
    ),
  );

  /// Pulse / 跃动: spring overshoot with brisk word lift, without floating.
  static const LyricPreset pulse = LyricPreset(
    countdown: LyricCountdown(
      direction: LyricCountdownDirection.rightToLeft,
      dotSize: 10,
      dotSpacing: 8,
      height: 30,
      spacing: 30,
      color: Color(0xFFFFBE98),
      breathDuration: Duration(milliseconds: 800),
    ),
    layout: LyricLayoutConfig(
      layoutMode: LyricLayoutMode.fixed,
      padding: EdgeInsets.symmetric(horizontal: 28),
      lineSpacing: 30,
      translationSpacing: 9,
    ),
    text: LyricTextConfig(
      textStyle: TextStyle(
        fontSize: 30,
        fontWeight: FontWeight.w700,
        height: 1.3,
        color: Color(0x80FFFFFF),
      ),
      activeTextStyle: TextStyle(),
      translationTextStyle: TextStyle(fontSize: 13, color: Color(0x99FFFFFF)),
    ),
    effects: LyricEffectsConfig(
      highlight: LyricHighlight.solid(Color(0xFFFFBE98), tailFadeWidth: 16),
      edgeFade: LyricEdgeFade.fraction(top: .12, bottom: .2),
    ),
    motion: LyricMotionConfig(
      scrollAnimation: LyricScrollAnimation.fixed(
        duration: Duration(milliseconds: 320),
      ),
      lineTransition: LyricLineTransitions.spring,
      wordEffects: LyricWordEffects(
        lift: 5,
        liftDuration: Duration(milliseconds: 180),
        simulateTiming: true,
      ),
      jumpScrollThreshold: 1,
    ),
  );

  /// Drift / 浮游: diagonal line drift, slow character float and spacious rows.
  static const LyricPreset drift = LyricPreset(
    countdown: LyricCountdown(
      direction: LyricCountdownDirection.rightToLeft,
      dotSize: 7,
      dotSpacing: 14,
      height: 26,
      spacing: 44,
      color: Color(0xFFD6D3FC),
      breathDuration: Duration(milliseconds: 2400),
    ),
    layout: LyricLayoutConfig(
      layoutMode: LyricLayoutMode.fixed,
      padding: EdgeInsets.symmetric(horizontal: 28),
      lineSpacing: 44,
      translationSpacing: 9,
    ),
    text: LyricTextConfig(
      textStyle: TextStyle(
        fontSize: 26,
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: Color(0x80FFFFFF),
      ),
      activeTextStyle: TextStyle(),
      translationTextStyle: TextStyle(fontSize: 13, color: Color(0x99FFFFFF)),
    ),
    effects: LyricEffectsConfig(
      highlight: LyricHighlight.solid(Color(0xFFD6D3FC), tailFadeWidth: 42),
      edgeFade: LyricEdgeFade.fraction(top: .25, bottom: .3),
    ),
    motion: LyricMotionConfig(
      scrollAnimation: LyricScrollAnimation.fixed(
        duration: Duration(milliseconds: 1100),
        curve: Curves.easeInOutCubic,
      ),
      lineTransition: LyricLineTransitions.drift,
      wordEffects: LyricWordEffects(
        floatAmplitude: 2,
        floatPeriod: Duration(milliseconds: 7200),
        floatStagger: Duration(milliseconds: 240),
      ),
      jumpScrollThreshold: 1,
    ),
  );

  /// Mist / 雾光: one large paragraph emerges from the haze. Both focus
  /// and the continuing wave across characters follow playback position.
  static const LyricPreset mist = LyricPreset(
    displayMode: LyricDisplayMode.activeLine,
    countdown: LyricCountdown(
      direction: LyricCountdownDirection.rightToLeft,
      dotSize: 8,
      dotSpacing: 12,
      spacing: 0,
      color: Color(0xFFCECFFF),
      breathDuration: Duration(milliseconds: 1600),
    ),
    holdLastLine: true,
    text: LyricTextConfig(
      textStyle: TextStyle(fontSize: 24, color: Color(0xFFCECFFF)),
      activeTextStyle: TextStyle(
        fontSize: 56,
        fontWeight: FontWeight.w800,
        height: 1.4,
        color: Color(0xFFCECFFF),
      ),
      translationTextStyle: TextStyle(
        fontSize: 18,
        height: 1.35,
        color: Color(0xDAFFFFFF),
      ),
      showTranslation: false,
    ),
    layout: LyricLayoutConfig(
      padding: EdgeInsets.symmetric(horizontal: 24),
      lineSpacing: 0,
      translationSpacing: 10,
    ),
    effects: LyricEffectsConfig(edgeFade: LyricEdgeFade.none()),
    motion: LyricMotionConfig(
      scrollAnimation: LyricScrollAnimation.none(),
      lineTransition: LyricLineTransitions.mist,
      wordEffects: LyricWordEffects(
        floatMode: LyricFloatMode.all,
        floatAmplitude: 1.6,
        floatPeriod: Duration(milliseconds: 1570),
        floatStagger: Duration(milliseconds: 105),
      ),
    ),
    interaction: LyricInteractionConfig(
      interactive: false,
      selectionSnapMode: LyricSelectionSnapMode.none,
      resumeDelay: null,
    ),
  );
}
