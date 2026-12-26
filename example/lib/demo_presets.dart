// @dart=3.8

import 'package:flutter/material.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'studio_localizations.dart';

/// Gallery metadata stays separate from the library's reusable configuration.
class DemoPreset {
  const DemoPreset({
    required this.id,
    required this.name,
    this.libraryName,
    required this.accent,
    required this.background,
    required this.preset,
  });
  final String id;
  final StudioText name;

  /// Field on [LyricPresets], or null for Studio-only configurations.
  final String? libraryName;
  final Color accent;
  final List<Color> background;
  final LyricPreset preset;
}

const curved3DPreset = LyricPreset(
  countdown: LyricCountdown(
    dotSize: 8,
    dotSpacing: 10,
    height: 28,
    spacing: 24,
    color: Color(0xFFF6EFFF),
    breathDuration: Duration(milliseconds: 1600),
  ),
  layoutMode: LyricLayoutMode.fixed,
  textStyle: TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w500,
    height: 1.3,
    color: Color(0xC3EBE6FF),
  ),
  activeTextStyle: TextStyle(color: Color(0xE6F6EFFF)),
  translationTextStyle: TextStyle(
    fontSize: 14,
    height: 1.35,
    color: Color(0xC9E3DDF7),
  ),
  textAlign: TextAlign.start,
  contentAlignment: LyricContentAlignment.start,
  padding: EdgeInsets.symmetric(horizontal: 40),
  lineSpacing: 24,
  translationSpacing: 4,
  activeAnchor: LyricAnchor.fraction(.48),
  selectionAnchor: LyricAnchor.fraction(.48),
  highlight: LyricHighlight.solid(Color(0xFFF6EFFF), tailFadeWidth: 18),
  edgeFade: LyricEdgeFade.fraction(top: .42, bottom: .46),
  edgeTransform: LyricEdgeTransform(rotateZ: 13, offsetX: -28, scale: .68),
  scrollAnimation: LyricScrollAnimation.fixed(
    duration: Duration(milliseconds: 540),
    curve: Curves.easeOutCubic,
  ),
  lineTransition: LyricLineTransitions.fade,
  jumpScrollThreshold: 1,
);

const spatialPreset = LyricPreset(
  displayMode: LyricDisplayMode.activeLine,
  camera: LyricCamera.spatial(),
  countdown: LyricCountdown(
    dotSize: 6,
    dotSpacing: 12,
    height: 32,
    spacing: 0,
    color: Color(0xFFFFFFFF),
    breathDuration: Duration(milliseconds: 1600),
  ),
  textStyle: TextStyle(fontSize: 14, color: Color(0xB3FFFFFF)),
  activeTextStyle: TextStyle(
    fontSize: 32,
    fontWeight: FontWeight.w500,
    letterSpacing: 1.2,
    height: 1.35,
    color: Color(0xCCFFFFFF),
  ),
  translationTextStyle: TextStyle(fontSize: 14, color: Color(0xB3FFFFFF)),
  padding: EdgeInsets.symmetric(horizontal: 28),
  lineSpacing: 0,
  translationSpacing: 12,
  highlight: LyricHighlight.solid(Color(0xFFFFFFFF), tailFadeWidth: 24),
  edgeFade: LyricEdgeFade.none(),
  scrollAnimation: LyricScrollAnimation.none(),
  lineTransition: LyricLineTransition.none(),
  interactive: false,
  selectionSnapMode: LyricSelectionSnapMode.none,
  resumeDelay: null,
);

LyricPreset _style({
  double size = 23,
  double activeSize = 30,
  Color accent = const Color(0xFFD5EDAD),
  TextAlign align = TextAlign.start,
  double anchor = .4,
  double spacing = 26,
  FontWeight weight = FontWeight.w600,
}) => LyricPresets.moss.copyWith(
  textStyle: TextStyle(
    fontSize: size,
    color: const Color(0x66FFFFFF),
    height: 1.35,
  ),
  activeTextStyle: TextStyle(
    fontSize: activeSize,
    color: const Color(0x88FFFFFF),
    fontWeight: weight,
    height: 1.35,
  ),
  translationTextStyle: const TextStyle(
    fontSize: 12,
    color: Color(0x66FFFFFF),
    height: 1.5,
  ),
  activeTranslationTextStyle: const TextStyle(
    fontSize: 13,
    color: Color(0xCCFFFFFF),
    height: 1.5,
  ),
  textAlign: align,
  contentAlignment: align == TextAlign.center
      ? LyricContentAlignment.center
      : align == TextAlign.end
      ? LyricContentAlignment.end
      : LyricContentAlignment.start,
  padding: const EdgeInsets.symmetric(horizontal: 28),
  activeAnchor: LyricAnchor.fraction(
    anchor,
    target: LyricAnchorTarget.mainText,
  ),
  lineSpacing: spacing,
  translationSpacing: 9,
  highlight: LyricHighlight.solid(accent, tailFadeWidth: 28),
  countdown: LyricCountdown(
    dotSize: activeSize * .27,
    dotSpacing: activeSize * .32,
    height: activeSize,
    spacing: spacing,
    color: accent,
    breathDuration: const Duration(milliseconds: 1600),
  ),
  edgeFade: const LyricEdgeFade.fraction(top: .12, bottom: .2),
  scrollAnimation: const LyricScrollAnimation.fixed(
    duration: Duration(milliseconds: 550),
  ),
);

final demoPresets = <DemoPreset>[
  DemoPreset(
    id: 'apple-music',
    name: const StudioText('Apple Music', 'Apple Music'),
    libraryName: 'appleMusic',
    accent: const Color(0xFFFFCCD5),
    background: const [Color(0xFF603B46), Color(0xFF251E29)],
    preset: LyricPresets.appleMusic,
  ),
  DemoPreset(
    id: 'curved-3d',
    name: const StudioText('Curved 3D', '3D 曲面'),
    accent: const Color(0xFFF6EFFF),
    background: const [Color(0xFF595570), Color(0xFF3A3D63), Color(0xFF6C5965)],
    preset: curved3DPreset,
  ),
  DemoPreset(
    id: 'spatial',
    name: const StudioText('Spatial', '空间'),
    accent: const Color(0xFFB3F5EF),
    background: const [Color(0xFF165564), Color(0xFF101B36), Color(0xFF38376D)],
    preset: spatialPreset,
  ),
  DemoPreset(
    id: 'moss',
    name: const StudioText('Moss', '苔原'),
    libraryName: 'moss',
    accent: const Color(0xFFD5EDAD),
    background: const [Color(0xFF273E36), Color(0xFF101F1C)],
    preset: LyricPresets.moss,
  ),
  DemoPreset(
    id: 'aurora',
    name: const StudioText('Aurora', '极光'),
    libraryName: 'aurora',
    accent: const Color(0xFF90E9EE),
    background: const [Color(0xFF283957), Color(0xFF17172E)],
    preset: LyricPresets.aurora,
  ),
  DemoPreset(
    id: 'cascade',
    name: const StudioText('Cascade', '瀑布'),
    libraryName: 'cascade',
    accent: const Color(0xFF9BDCEB),
    background: const [Color(0xFF294752), Color(0xFF17272F)],
    preset: LyricPresets.cascade,
  ),
  DemoPreset(
    id: 'pulse',
    name: const StudioText('Pulse', '跃动'),
    libraryName: 'pulse',
    accent: const Color(0xFFFFBE98),
    background: const [Color(0xFF633E3D), Color(0xFF2C2029)],
    preset: LyricPresets.pulse,
  ),
  DemoPreset(
    id: 'editorial',
    name: const StudioText('Editorial', '字刊'),
    accent: const Color(0xFFFFD2AD),
    background: const [Color(0xFF583F36), Color(0xFF291F20)],
    preset:
        _style(
          size: 25,
          activeSize: 38,
          accent: const Color(0xFFFFD2AD),
          anchor: .32,
          spacing: 34,
          weight: FontWeight.w800,
        ).copyWith(
          highlight: const LyricHighlight.none(),
          lineTransition: LyricLineTransitions.paper,
        ),
  ),
  DemoPreset(
    id: 'cinema',
    name: const StudioText('Cinema', '银幕'),
    libraryName: 'cinema',
    accent: const Color(0xFFE9D9B4),
    background: const [Color(0xFF393A38), Color(0xFF171B1C)],
    preset: LyricPresets.cinema,
  ),
  DemoPreset(
    id: 'neon',
    name: const StudioText('Neon', '霓虹'),
    accent: const Color(0xFFF4A3EB),
    background: const [Color(0xFF432346), Color(0xFF211B32)],
    preset:
        _style(
          align: TextAlign.center,
          activeSize: 34,
          accent: const Color(0xFFF4A3EB),
          spacing: 30,
          anchor: .46,
        ).copyWith(
          highlight: const LyricHighlight.gradient(
            LinearGradient(colors: [Color(0xFFF49AFF), Color(0xFF8CEEFF)]),
            tailFadeWidth: 16,
          ),
          scrollAnimation: const LyricScrollAnimation.fixed(
            duration: Duration(milliseconds: 650),
            curve: Curves.easeOutCubic,
          ),
          lineTransition: LyricLineTransitions.zoom,
        ),
  ),
  DemoPreset(
    id: 'letter',
    name: const StudioText('Letter', '来信'),
    accent: const Color(0xFFF2C2B2),
    background: const [Color(0xFF54414A), Color(0xFF29232F)],
    preset: _style(
      align: TextAlign.end,
      size: 19,
      activeSize: 25,
      accent: const Color(0xFFF2C2B2),
      spacing: 24,
      weight: FontWeight.w400,
    ).copyWith(lineTransition: LyricLineTransitions.pendulum),
  ),
  DemoPreset(
    id: 'terminal',
    name: const StudioText('Terminal', '频率'),
    accent: const Color(0xFFB5F58A),
    background: const [Color(0xFF263C32), Color(0xFF121F1C)],
    preset:
        _style(
          size: 16,
          activeSize: 19,
          accent: const Color(0xFFB5F58A),
          spacing: 16,
          anchor: .35,
        ).copyWith(
          textStyle: const TextStyle(
            fontSize: 16,
            color: Color(0x77FFFFFF),
            fontFamily: 'monospace',
          ),
          activeTextStyle: const TextStyle(
            fontSize: 19,
            color: Color(0x88FFFFFF),
            fontFamily: 'monospace',
            fontWeight: FontWeight.bold,
          ),
          scrollAnimation: const LyricScrollAnimation.fixed(
            duration: Duration(milliseconds: 180),
            curve: Curves.linear,
          ),
          lineTransition: LyricLineTransitions.step.copyWith(
            enterDuration: const Duration(milliseconds: 330),
            exitDuration: const Duration(milliseconds: 180),
          ),
        ),
  ),
  DemoPreset(
    id: 'float',
    name: const StudioText('Drift', '浮游'),
    libraryName: 'drift',
    accent: const Color(0xFFD6D3FC),
    background: const [Color(0xFF3B405E), Color(0xFF222738)],
    preset: LyricPresets.drift,
  ),
];
