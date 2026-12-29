import 'package:flutter/widgets.dart';

import 'lyric_effects.dart';
import 'value.dart';

/// Typeface, selection colors and translation visibility for a lyric paragraph.
final class LyricTextConfig extends PresetValue {
  final TextStyle textStyle;
  final TextStyle activeTextStyle;
  final TextStyle translationTextStyle;
  final bool translationInheritsTextStyle;
  final TextStyle activeTranslationTextStyle;
  final Color? selectedTextColor;
  final Color? selectedTranslationTextColor;

  /// Include translations and their spacing without changing the document.
  final bool showTranslation;

  const LyricTextConfig({
    this.textStyle = const TextStyle(fontSize: 14),
    this.activeTextStyle = const TextStyle(fontSize: 18),
    this.translationTextStyle = const TextStyle(fontSize: 12),
    this.translationInheritsTextStyle = true,
    this.activeTranslationTextStyle = const TextStyle(),
    this.selectedTextColor,
    this.selectedTranslationTextColor,
    this.showTranslation = true,
  });

  /// Keeps the current value of every omitted field.
  /// Null keeps a value. Use its clear flag to remove it instead.
  LyricTextConfig copyWith({
    TextStyle? textStyle,
    TextStyle? activeTextStyle,
    TextStyle? translationTextStyle,
    bool? translationInheritsTextStyle,
    TextStyle? activeTranslationTextStyle,
    Color? selectedTextColor,
    bool clearSelectedTextColor = false,
    Color? selectedTranslationTextColor,
    bool clearSelectedTranslationTextColor = false,
    bool? showTranslation,
  }) {
    if (clearSelectedTextColor && selectedTextColor != null) {
      throw ArgumentError('Cannot set and clear selectedTextColor together.');
    }
    if (clearSelectedTranslationTextColor &&
        selectedTranslationTextColor != null) {
      throw ArgumentError(
          'Cannot set and clear selectedTranslationTextColor together.');
    }
    return LyricTextConfig(
      textStyle: textStyle ?? this.textStyle,
      activeTextStyle: activeTextStyle ?? this.activeTextStyle,
      translationTextStyle: translationTextStyle ?? this.translationTextStyle,
      translationInheritsTextStyle:
          translationInheritsTextStyle ?? this.translationInheritsTextStyle,
      activeTranslationTextStyle:
          activeTranslationTextStyle ?? this.activeTranslationTextStyle,
      selectedTextColor: clearSelectedTextColor
          ? null
          : (selectedTextColor ?? this.selectedTextColor),
      selectedTranslationTextColor: clearSelectedTranslationTextColor
          ? null
          : (selectedTranslationTextColor ?? this.selectedTranslationTextColor),
      showTranslation: showTranslation ?? this.showTranslation,
    );
  }

  @override
  List<Object?> get values => [
        textStyle,
        activeTextStyle,
        translationTextStyle,
        translationInheritsTextStyle,
        activeTranslationTextStyle,
        selectedTextColor,
        selectedTranslationTextColor,
        showTranslation,
      ];
}

/// Line alignment, spacing, wrapping and viewport anchors.
final class LyricLayoutConfig extends PresetValue {
  final TextAlign textAlign;
  final LyricContentAlignment contentAlignment;
  final EdgeInsetsGeometry padding;
  final double lineSpacing;
  final double translationSpacing;
  final LyricAnchor activeAnchor;
  final LyricAnchor selectionAnchor;

  /// Choose whether active and inactive styles wrap independently.
  final LyricLayoutMode layoutMode;

  const LyricLayoutConfig({
    this.textAlign = TextAlign.center,
    this.contentAlignment = LyricContentAlignment.center,
    this.padding = const EdgeInsets.symmetric(horizontal: 20),
    this.lineSpacing = 20,
    this.translationSpacing = 5,
    this.activeAnchor = const LyricAnchor.fraction(0.5),
    this.selectionAnchor = const LyricAnchor.fraction(0.5),
    this.layoutMode = LyricLayoutMode.dualStyle,
  })  : assert(lineSpacing >= 0 && lineSpacing < double.infinity),
        assert(translationSpacing >= 0 && translationSpacing < double.infinity);

  /// Keeps the current value of every omitted field.
  LyricLayoutConfig copyWith({
    TextAlign? textAlign,
    LyricContentAlignment? contentAlignment,
    EdgeInsetsGeometry? padding,
    double? lineSpacing,
    double? translationSpacing,
    LyricAnchor? activeAnchor,
    LyricAnchor? selectionAnchor,
    LyricLayoutMode? layoutMode,
  }) {
    return LyricLayoutConfig(
      textAlign: textAlign ?? this.textAlign,
      contentAlignment: contentAlignment ?? this.contentAlignment,
      padding: padding ?? this.padding,
      lineSpacing: lineSpacing ?? this.lineSpacing,
      translationSpacing: translationSpacing ?? this.translationSpacing,
      activeAnchor: activeAnchor ?? this.activeAnchor,
      selectionAnchor: selectionAnchor ?? this.selectionAnchor,
      layoutMode: layoutMode ?? this.layoutMode,
    );
  }

  @override
  List<Object?> get values => [
        textAlign,
        contentAlignment,
        padding,
        lineSpacing,
        translationSpacing,
        activeAnchor,
        selectionAnchor,
        layoutMode,
      ];
}

/// Scroll timing, line transitions and playback-driven word effects.
final class LyricMotionConfig extends PresetValue {
  final LyricScrollAnimation scrollAnimation;
  final LyricLineTransition lineTransition;
  final LyricLineMotion lineMotion;
  final LyricWordEffects wordEffects;

  /// Jump beyond this many viewport heights. Null animates any distance.
  final double? jumpScrollThreshold;

  const LyricMotionConfig({
    this.scrollAnimation = const LyricScrollAnimation.fixed(),
    this.lineTransition = const LyricLineTransition(),
    this.lineMotion = const LyricLineMotion(),
    this.wordEffects = const LyricWordEffects(),
    this.jumpScrollThreshold,
  });

  /// Keeps the current value of every omitted field.
  /// Null keeps a value. Use its clear flag to remove it instead.
  LyricMotionConfig copyWith({
    LyricScrollAnimation? scrollAnimation,
    LyricLineTransition? lineTransition,
    LyricLineMotion? lineMotion,
    LyricWordEffects? wordEffects,
    double? jumpScrollThreshold,
    bool clearJumpScrollThreshold = false,
  }) {
    if (clearJumpScrollThreshold && jumpScrollThreshold != null) {
      throw ArgumentError('Cannot set and clear jumpScrollThreshold together.');
    }
    return LyricMotionConfig(
      scrollAnimation: scrollAnimation ?? this.scrollAnimation,
      lineTransition: lineTransition ?? this.lineTransition,
      lineMotion: lineMotion ?? this.lineMotion,
      wordEffects: wordEffects ?? this.wordEffects,
      jumpScrollThreshold: clearJumpScrollThreshold
          ? null
          : (jumpScrollThreshold ?? this.jumpScrollThreshold),
    );
  }

  @override
  List<Object?> get values => [
        scrollAnimation,
        lineTransition,
        lineMotion,
        wordEffects,
        jumpScrollThreshold,
      ];
}

/// Highlight, edge fading, distance blur and spatial projection.
final class LyricEffectsConfig extends PresetValue {
  final LyricHighlight highlight;
  final LyricEdgeFade edgeFade;
  final LyricDistanceBlur distanceBlur;

  /// Move through a single paragraph in active-line mode.
  final LyricCamera camera;

  /// Project a list or roll single lines around a cylinder.
  final LyricEdgeTransform edgeTransform;

  const LyricEffectsConfig({
    this.highlight = const LyricHighlight.none(),
    this.edgeFade = const LyricEdgeFade.pixels(top: 32, bottom: 32),
    this.distanceBlur = const LyricDistanceBlur(),
    this.camera = const LyricCamera.none(),
    this.edgeTransform = const LyricEdgeTransform(),
  });

  /// Keeps the current value of every omitted field.
  LyricEffectsConfig copyWith({
    LyricHighlight? highlight,
    LyricEdgeFade? edgeFade,
    LyricDistanceBlur? distanceBlur,
    LyricCamera? camera,
    LyricEdgeTransform? edgeTransform,
  }) {
    return LyricEffectsConfig(
      highlight: highlight ?? this.highlight,
      edgeFade: edgeFade ?? this.edgeFade,
      distanceBlur: distanceBlur ?? this.distanceBlur,
      camera: camera ?? this.camera,
      edgeTransform: edgeTransform ?? this.edgeTransform,
    );
  }

  @override
  List<Object?> get values => [
        highlight,
        edgeFade,
        distanceBlur,
        camera,
        edgeTransform,
      ];
}

/// Gesture handling, selection snapping and resuming playback follow.
final class LyricInteractionConfig extends PresetValue {
  final bool interactive;
  final LyricSelectionSnapMode selectionSnapMode;
  final Duration selectionSnapDelay;
  final Duration? resumeDelay;
  final bool resumeOnTap;

  const LyricInteractionConfig({
    this.interactive = true,
    this.selectionSnapMode = LyricSelectionSnapMode.afterScroll,
    this.selectionSnapDelay = const Duration(milliseconds: 320),
    this.resumeDelay = const Duration(seconds: 3),
    this.resumeOnTap = true,
  });

  /// Keeps the current value of every omitted field.
  /// Null keeps a value. Use its clear flag to remove it instead.
  LyricInteractionConfig copyWith({
    bool? interactive,
    LyricSelectionSnapMode? selectionSnapMode,
    Duration? selectionSnapDelay,
    Duration? resumeDelay,
    bool clearResumeDelay = false,
    bool? resumeOnTap,
  }) {
    if (clearResumeDelay && resumeDelay != null) {
      throw ArgumentError('Cannot set and clear resumeDelay together.');
    }
    return LyricInteractionConfig(
      interactive: interactive ?? this.interactive,
      selectionSnapMode: selectionSnapMode ?? this.selectionSnapMode,
      selectionSnapDelay: selectionSnapDelay ?? this.selectionSnapDelay,
      resumeDelay: clearResumeDelay ? null : (resumeDelay ?? this.resumeDelay),
      resumeOnTap: resumeOnTap ?? this.resumeOnTap,
    );
  }

  @override
  List<Object?> get values => [
        interactive,
        selectionSnapMode,
        selectionSnapDelay,
        resumeDelay,
        resumeOnTap,
      ];
}
