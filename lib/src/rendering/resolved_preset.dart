import 'package:flutter/widgets.dart';
import '../preset/lyric_effects.dart';
import '../preset/lyric_preset.dart';
import '../preset/mist_transition.dart';

/// Ambient values are resolved once per dependency change, never per frame.
class ResolvedPreset {
  final LyricPreset preset;
  final TextStyle textStyle;
  final TextStyle activeTextStyle;
  final TextStyle translationTextStyle;
  final TextStyle activeTranslationTextStyle;
  final EdgeInsets padding;
  final TextDirection direction;
  final double textScaleFactor;
  final double devicePixelRatio;
  final Locale? locale;

  ResolvedPreset(this.preset,
      {TextStyle ambient = const TextStyle(color: Color(0xFF000000)),
      this.direction = TextDirection.ltr,
      this.textScaleFactor = 1,
      this.devicePixelRatio = 1,
      this.locale})
      : textStyle = ambient.merge(preset.textStyle),
        activeTextStyle =
            ambient.merge(preset.textStyle).merge(preset.activeTextStyle),
        translationTextStyle = ambient
            .merge(preset.translationInheritsTextStyle
                ? preset.textStyle
                : const TextStyle())
            .merge(preset.translationTextStyle),
        activeTranslationTextStyle = ambient
            .merge(preset.translationInheritsTextStyle
                ? preset.textStyle
                : const TextStyle())
            .merge(preset.translationTextStyle)
            .merge(preset.activeTranslationTextStyle),
        padding = preset.padding.resolve(direction);

  Color get selectedTextColor =>
      preset.selectedTextColor ??
      activeTextStyle.color ??
      activeTextStyle.foreground?.color ??
      const Color(0xFF000000);
  Color get selectedTranslationTextColor =>
      preset.selectedTranslationTextColor ??
      activeTranslationTextStyle.color ??
      activeTranslationTextStyle.foreground?.color ??
      const Color(0xFF000000);

  double contentOffsetX(double width, double containerWidth) {
    switch (preset.contentAlignment) {
      case LyricContentAlignment.center:
        return (containerWidth - width) / 2;
      case LyricContentAlignment.start:
        return direction == TextDirection.ltr ? 0 : containerWidth - width;
      case LyricContentAlignment.end:
        return direction == TextDirection.ltr ? containerWidth - width : 0;
    }
  }

  /// Validate before changing any live state, including in release builds.
  void validate() {
    final value = preset;
    if ([
      value.selectionSnapDelay,
      value.lineTransition.enterDuration,
      value.lineTransition.exitDuration,
      value.lineMotion.delay,
      value.lineMotion.maxDelay,
      value.lineMotion.waveDuration,
      value.wordEffects.liftDuration,
      value.wordEffects.floatPeriod,
      value.wordEffects.floatStagger,
      value.countdown.breathDuration,
      if (value.resumeDelay != null) value.resumeDelay!
    ].any((d) => d.isNegative)) {
      throw ArgumentError('Lyric delays and durations must be non-negative.');
    }
    if (value.countdown.dotDuration <= Duration.zero) {
      throw ArgumentError('Countdown dotDuration must be positive.');
    }
    final edge = value.edgeTransform;
    _checkRange(edge.cylinderCurvature, 'cylinderCurvature', 0, 2);
    _checkRange(edge.rotateX, 'rotateX', -75, 75);
    _checkRange(edge.rotateY, 'rotateY', -60, 60);
    _checkRange(edge.rotateZ, 'rotateZ', -30, 30);
    _checkRange(edge.offsetX, 'offsetX', -double.maxFinite, double.maxFinite);
    _checkRange(edge.scale, 'scale', .5, 1);
    final camera = value.camera;
    if (!camera.lineWidthFactor.isFinite || camera.lineWidthFactor <= 0) {
      throw ArgumentError(
          'camera.lineWidthFactor must be finite and positive.');
    }
    if (!camera.lineOpacity.isFinite ||
        camera.lineOpacity < 0 ||
        camera.lineOpacity > 1) {
      throw ArgumentError('camera.lineOpacity must be between 0 and 1.');
    }
    final inactive = value.lineTransition.state(false);
    if (!inactive.offset.dx.isFinite ||
        !inactive.offset.dy.isFinite ||
        !inactive.scale.isFinite ||
        inactive.scale <= 0 ||
        !inactive.blurSigma.isFinite) {
      throw ArgumentError(
          'Composed line effects must have finite bounds and positive scale.');
    }
    final jump = value.jumpScrollThreshold;
    if (jump != null && (!jump.isFinite || jump < 0)) {
      throw ArgumentError(
          'jumpScrollThreshold must be finite and non-negative.');
    }
  }

  static void _checkRange(double value, String name, double min, double max) {
    if (!value.isFinite || value < min || value > max) {
      throw ArgumentError.value(value, 'edgeTransform.$name',
          'Expected a finite value in [$min, $max].');
    }
  }

  MistTransition? get mist {
    final transition = preset.lineTransition;
    return preset.displayMode == LyricDisplayMode.activeLine &&
            !preset.hasCamera &&
            transition is MistTransition
        ? transition
        : null;
  }

  // No outgoing paragraph changes style in these playback-driven views.
  bool get singleStyle =>
      mist != null || (preset.hasCamera && preset.distanceBlur.maxSigma == 0);

  bool needsTextLayout(ResolvedPreset old) {
    if (singleStyle != old.singleStyle ||
        preset.showTranslation != old.preset.showTranslation ||
        preset.layoutMode != old.preset.layoutMode ||
        preset.wordEffects.lift != old.preset.wordEffects.lift ||
        preset.wordEffects.floatAmplitude !=
            old.preset.wordEffects.floatAmplitude ||
        preset.wordEffects.simulateTiming !=
            old.preset.wordEffects.simulateTiming ||
        direction != old.direction ||
        textScaleFactor != old.textScaleFactor ||
        locale != old.locale ||
        preset.textAlign != old.preset.textAlign) {
      return true;
    }
    bool changed(TextStyle a, TextStyle b) =>
        a.compareTo(b) == RenderComparison.layout;
    return changed(textStyle, old.textStyle) ||
        changed(activeTextStyle, old.activeTextStyle) ||
        changed(translationTextStyle, old.translationTextStyle) ||
        changed(activeTranslationTextStyle, old.activeTranslationTextStyle);
  }

  /// A parent rebuild can resolve an equivalent style. Device pixel ratio
  /// only invalidates the glyph atlas, which is managed separately.
  bool samePresentation(ResolvedPreset old) =>
      identical(this, old) ||
      (preset == old.preset &&
          padding == old.padding &&
          direction == old.direction &&
          textScaleFactor == old.textScaleFactor &&
          locale == old.locale &&
          sameTextPaint(old));

  bool sameTextPaint(ResolvedPreset old) =>
      textStyle == old.textStyle &&
      activeTextStyle == old.activeTextStyle &&
      translationTextStyle == old.translationTextStyle &&
      activeTranslationTextStyle == old.activeTranslationTextStyle;
}
