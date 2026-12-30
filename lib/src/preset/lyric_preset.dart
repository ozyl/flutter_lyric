import 'package:flutter/widgets.dart';

import '../view/lyric_details.dart';
import 'lyric_countdown.dart';
import 'lyric_effects.dart';
import 'lyric_preset_config.dart';
import 'value.dart';

export 'lyric_preset_config.dart';

/// An immutable lyric experience. Compose presets from independent groups
/// or customize a built-in value with [copyWith]. Keep application-specific
/// state in a separate object that holds a preset.
final class LyricPreset extends PresetValue {
  /// Display a scrolling list or a single active paragraph.
  final LyricDisplayMode displayMode;

  /// Keep the last lyric through trailing blank cues in active-line mode.
  final bool holdLastLine;

  /// Typeface, selection colors and translation visibility for a lyric paragraph.
  final LyricTextConfig text;

  /// Line alignment, spacing, wrapping and viewport anchors.
  final LyricLayoutConfig layout;

  /// Scroll timing, line transitions and playback-driven word effects.
  final LyricMotionConfig motion;

  /// Highlight, edge fading, distance blur and spatial projection.
  final LyricEffectsConfig effects;

  /// Gesture handling, selection snapping and resuming playback follow.
  final LyricInteractionConfig interaction;

  /// Upcoming lyrics and optional dots during intros and interludes.
  final LyricCountdown countdown;

  /// Content to show when no lyric lines are available.
  final WidgetBuilder? emptyBuilder;

  /// Draw behind the selected row while browsing.
  final LyricSelectionBuilder? selectionBackgroundBuilder;

  /// Draw in front of the selected row while browsing.
  final LyricSelectionBuilder? selectionForegroundBuilder;

  const LyricPreset({
    this.displayMode = LyricDisplayMode.scrollable,
    this.holdLastLine = false,
    this.text = const LyricTextConfig(),
    this.layout = const LyricLayoutConfig(),
    this.motion = const LyricMotionConfig(),
    this.effects = const LyricEffectsConfig(),
    this.interaction = const LyricInteractionConfig(),
    this.countdown = const LyricCountdown(),
    this.emptyBuilder,
    this.selectionBackgroundBuilder,
    this.selectionForegroundBuilder,
  });

  /// Whether this preset requests a camera, before reduced motion is applied.
  bool get hasCamera =>
      displayMode == LyricDisplayMode.activeLine && effects.camera.enabled;

  /// Whether to draw dots during an eligible gap in this display mode.
  /// A single-line preview can show the upcoming lyric without dots.
  bool get showsCountdownDots =>
      countdown.enabled &&
      (displayMode == LyricDisplayMode.scrollable ||
          countdown.showDotsInActiveLine);

  /// Whether this scrolling list requests a non-identity projection.
  bool get hasPerspective =>
      displayMode == LyricDisplayMode.scrollable &&
      !effects.edgeTransform.isIdentity;

  /// Replace entire groups or edit one with its own copyWith.
  ///
  /// ```dart
  /// final base = LyricPresets.aurora;
  /// final compact = base.copyWith(layout: base.layout.copyWith(lineSpacing: 8));
  /// ```
  ///
  /// Null keeps a value. Use its clear flag to remove it instead.
  LyricPreset copyWith({
    LyricDisplayMode? displayMode,
    bool? holdLastLine,
    LyricTextConfig? text,
    LyricLayoutConfig? layout,
    LyricMotionConfig? motion,
    LyricEffectsConfig? effects,
    LyricInteractionConfig? interaction,
    LyricCountdown? countdown,
    WidgetBuilder? emptyBuilder,
    bool clearEmptyBuilder = false,
    LyricSelectionBuilder? selectionBackgroundBuilder,
    bool clearSelectionBackgroundBuilder = false,
    LyricSelectionBuilder? selectionForegroundBuilder,
    bool clearSelectionForegroundBuilder = false,
  }) {
    if (clearEmptyBuilder && emptyBuilder != null) {
      throw ArgumentError('Cannot set and clear emptyBuilder together.');
    }
    if (clearSelectionBackgroundBuilder && selectionBackgroundBuilder != null) {
      throw ArgumentError(
          'Cannot set and clear selectionBackgroundBuilder together.');
    }
    if (clearSelectionForegroundBuilder && selectionForegroundBuilder != null) {
      throw ArgumentError(
          'Cannot set and clear selectionForegroundBuilder together.');
    }
    return LyricPreset(
      displayMode: displayMode ?? this.displayMode,
      holdLastLine: holdLastLine ?? this.holdLastLine,
      text: text ?? this.text,
      layout: layout ?? this.layout,
      motion: motion ?? this.motion,
      effects: effects ?? this.effects,
      interaction: interaction ?? this.interaction,
      countdown: countdown ?? this.countdown,
      emptyBuilder:
          clearEmptyBuilder ? null : (emptyBuilder ?? this.emptyBuilder),
      selectionBackgroundBuilder: clearSelectionBackgroundBuilder
          ? null
          : (selectionBackgroundBuilder ?? this.selectionBackgroundBuilder),
      selectionForegroundBuilder: clearSelectionForegroundBuilder
          ? null
          : (selectionForegroundBuilder ?? this.selectionForegroundBuilder),
    );
  }

  @override
  List<Object?> get values => [
        displayMode,
        holdLastLine,
        text,
        layout,
        motion,
        effects,
        interaction,
        countdown,
        emptyBuilder,
        selectionBackgroundBuilder,
        selectionForegroundBuilder,
      ];

  @override
  String toString() =>
      'LyricPreset($displayMode, ${layout.contentAlignment}, interactive: ${interaction.interactive})';
}
