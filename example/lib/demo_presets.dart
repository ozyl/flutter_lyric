// @dart=3.8

import 'package:flutter/material.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'mist_backdrop.dart';
import 'spatial_backdrops.dart';
import 'studio_localizations.dart';

const mistJade = Color(0xFFBCFFF5);

enum PlayerArt { cover, disc, none }

enum PlayButton { plain, solid, outline, tile, glow }

enum ProgressTrack { smooth, fine, dial, blocks, pulse }

/// Visual choices for the example's player. The title and progress colors
/// also use the preset's typography, accent and lyric highlight gradient.
class PlayerStyle {
  const PlayerStyle(this.art, this.button, [this.track = ProgressTrack.smooth]);

  final PlayerArt art;
  final PlayButton button;
  final ProgressTrack track;
}

/// Gallery metadata stays separate from the library's reusable configuration.
class DemoPreset {
  const DemoPreset({
    required this.id,
    required this.name,
    this.libraryName,
    this.caption,
    required this.accent,
    required this.background,
    required this.player,
    this.backdrop,
    required this.preset,
  });
  final String id;
  final StudioText name;

  /// Field on [LyricPresets], or null for Studio-only configurations.
  final String? libraryName;
  final StudioText? caption;
  final Color accent;
  final List<Color> background;
  final PlayerStyle player;

  /// Optional scenery shared by the gallery, preview and immersive player.
  final Widget? backdrop;
  final LyricPreset preset;

  bool get isMist => libraryName == 'mist';
  bool get isVinyl => id == 'vinyl';

  bool supportsImmersive(LyricPreset value) =>
      value.hasCamera ||
      (isMist && value.displayMode == LyricDisplayMode.activeLine);

  // Keep the scene in sync with the editable text color, including undo,
  // comparison and reset. Changing opacity alone preserves the palette.
  bool usesJade(LyricPreset draft) =>
      isMist &&
      draft.text.activeTextStyle.color?.withValues(alpha: 1) == mistJade;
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
  layout: LyricLayoutConfig(
    layoutMode: LyricLayoutMode.fixed,
    textAlign: TextAlign.start,
    contentAlignment: LyricContentAlignment.start,
    padding: EdgeInsets.symmetric(horizontal: 40),
    lineSpacing: 24,
    translationSpacing: 4,
    activeAnchor: LyricAnchor.fraction(.48),
    selectionAnchor: LyricAnchor.fraction(.48),
  ),
  text: LyricTextConfig(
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
  ),
  effects: LyricEffectsConfig(
    highlight: LyricHighlight.solid(Color(0xFFF6EFFF), tailFadeWidth: 18),
    edgeFade: LyricEdgeFade.fraction(top: .42, bottom: .46),
    edgeTransform: LyricEdgeTransform(rotateZ: 13, offsetX: -28, scale: .68),
  ),
  motion: LyricMotionConfig(
    scrollAnimation: LyricScrollAnimation.fixed(
      duration: Duration(milliseconds: 540),
      curve: Curves.easeOutCubic,
    ),
    lineTransition: LyricLineTransitions.fade,
    jumpScrollThreshold: 1,
  ),
);

const spatialPreset = LyricPreset(
  displayMode: LyricDisplayMode.activeLine,
  countdown: LyricCountdown(
    dotSize: 6,
    dotSpacing: 12,
    height: 32,
    spacing: 0,
    color: Color(0xFFFFFFFF),
    breathDuration: Duration(milliseconds: 1600),
  ),
  text: LyricTextConfig(
    textStyle: TextStyle(fontSize: 14, color: Color(0xB3FFFFFF)),
    activeTextStyle: TextStyle(
      fontSize: 32,
      fontWeight: FontWeight.w500,
      letterSpacing: 1.2,
      height: 1.35,
      color: Color(0xCCFFFFFF),
    ),
    translationTextStyle: TextStyle(fontSize: 14, color: Color(0xB3FFFFFF)),
  ),
  layout: LyricLayoutConfig(
    padding: EdgeInsets.symmetric(horizontal: 28),
    lineSpacing: 0,
    translationSpacing: 12,
  ),
  effects: LyricEffectsConfig(
    highlight: LyricHighlight.solid(Color(0xFFFFFFFF), tailFadeWidth: 24),
    edgeFade: LyricEdgeFade.none(),
    camera: LyricCamera.spatial(),
  ),
  motion: LyricMotionConfig(
    scrollAnimation: LyricScrollAnimation.none(),
    lineTransition: LyricLineTransition.none(),
  ),
  interaction: LyricInteractionConfig(
    interactive: false,
    selectionSnapMode: LyricSelectionSnapMode.none,
    resumeDelay: null,
  ),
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
  text: LyricPresets.moss.text.copyWith(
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
  ),
  layout: LyricPresets.moss.layout.copyWith(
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
  ),
  effects: LyricPresets.moss.effects.copyWith(
    highlight: LyricHighlight.solid(accent, tailFadeWidth: 28),
    edgeFade: const LyricEdgeFade.fraction(top: .12, bottom: .2),
  ),
  countdown: LyricCountdown(
    dotSize: activeSize * .27,
    dotSpacing: activeSize * .32,
    height: activeSize,
    spacing: spacing,
    color: accent,
    breathDuration: const Duration(milliseconds: 1600),
  ),
  motion: LyricPresets.moss.motion.copyWith(
    scrollAnimation: const LyricScrollAnimation.fixed(
      duration: Duration(milliseconds: 550),
    ),
  ),
);

final _editorial = _style(
  size: 25,
  activeSize: 38,
  accent: const Color(0xFFFFD2AD),
  anchor: .32,
  spacing: 34,
  weight: FontWeight.w800,
);

final _neon = _style(
  align: TextAlign.center,
  activeSize: 34,
  accent: const Color(0xFFF4A3EB),
  spacing: 30,
  anchor: .46,
);

final _letter = _style(
  align: TextAlign.end,
  size: 19,
  activeSize: 25,
  accent: const Color(0xFFF2C2B2),
  spacing: 24,
  weight: FontWeight.w400,
);

final _terminal = _style(
  size: 16,
  activeSize: 19,
  accent: const Color(0xFFB5F58A),
  spacing: 16,
  anchor: .35,
);

final demoPresets = <DemoPreset>[
  DemoPreset(
    id: 'apple-music',
    name: const StudioText('Apple Music', 'Apple Music'),
    libraryName: 'appleMusic',
    player: const PlayerStyle(PlayerArt.cover, PlayButton.plain),
    accent: const Color(0xFFFFCCD5),
    background: const [Color(0xFF603B46), Color(0xFF251E29)],
    preset: LyricPresets.appleMusic,
  ),
  DemoPreset(
    id: 'prism',
    name: const StudioText('Prism', '棱镜'),
    caption: const StudioText('Camera · Refraction', '运镜 · 折射光束'),
    player: const PlayerStyle(PlayerArt.cover, PlayButton.tile),
    accent: const Color(0xFF94F7FF),
    background: const [Color(0xFF364FAD), Color(0xFF100F2B)],
    backdrop: prismBackdrop,
    preset: spatialPreset.copyWith(
      effects: spatialPreset.effects.copyWith(
        camera: const LyricCamera.spatial(
          lineColor: Color(0xFF91ECFF),
          lineWidthFactor: 1.65,
          lineOpacity: .72,
          showLineLights: false,
        ),
        highlight: const LyricHighlight.gradient(
          LinearGradient(colors: [Color(0xFF88FCFF), Color(0xFFE7C2FF)]),
          tailFadeWidth: 14,
        ),
      ),
      layout: spatialPreset.layout.copyWith(
        textAlign: TextAlign.start,
        contentAlignment: LyricContentAlignment.start,
      ),
      text: spatialPreset.text.copyWith(
        activeTextStyle: const TextStyle(
          fontSize: 42,
          fontWeight: FontWeight.w800,
          letterSpacing: -1.2,
          height: 1.1,
          color: Color(0xBDBBC9F5),
        ),
        translationTextStyle: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: Color(0xDDCCD9FF),
        ),
      ),
      countdown: spatialPreset.countdown.copyWith(
        dotSize: 9,
        dotSpacing: 7,
        color: const Color(0xFF94F7FF),
      ),
      motion: spatialPreset.motion.copyWith(
        wordEffects: const LyricWordEffects(
          lift: 3,
          liftDuration: Duration(milliseconds: 260),
          simulateTiming: true,
        ),
      ),
    ),
  ),
  DemoPreset(
    id: 'curved-3d',
    name: const StudioText('Curved 3D', '3D 曲面'),
    caption: const StudioText('3D · Curved list', '3D · 弧形排列'),
    player: const PlayerStyle(PlayerArt.disc, PlayButton.outline),
    accent: const Color(0xFFF6EFFF),
    background: const [Color(0xFF595570), Color(0xFF3A3D63), Color(0xFF6C5965)],
    preset: curved3DPreset,
  ),
  DemoPreset(
    id: 'spatial',
    name: const StudioText('Spatial', '空间'),
    caption: const StudioText('Camera · Stars', '运镜 · 星轨'),
    player: const PlayerStyle(
      PlayerArt.none,
      PlayButton.outline,
      ProgressTrack.fine,
    ),
    accent: const Color(0xFFB3F5EF),
    background: const [Color(0xFF165564), Color(0xFF101B36), Color(0xFF38376D)],
    preset: spatialPreset,
  ),
  const DemoPreset(
    id: 'mist',
    name: StudioText('Mist', '雾光'),
    libraryName: 'mist',
    caption: StudioText('Soft focus · Haze', '朦胧聚焦 · 流雾'),
    player: PlayerStyle(PlayerArt.none, PlayButton.plain, ProgressTrack.fine),
    accent: Color(0xFFCECFFF),
    background: [Color(0xFF575980), Color(0xFF222335)],
    backdrop: MistBackdrop(jade: false),
    preset: LyricPresets.mist,
  ),
  const DemoPreset(
    id: 'reel',
    name: StudioText('Reel', '滚筒'),
    caption: StudioText('3D · Single-line roll', '3D · 单句翻转'),
    player: PlayerStyle(PlayerArt.disc, PlayButton.solid, ProgressTrack.dial),
    accent: Color(0xFF88FFDC),
    background: [Color(0xFF103C3A), Color(0xFF081A1E)],
    backdrop: reelBackdrop,
    preset: LyricPreset(
      displayMode: LyricDisplayMode.activeLine,
      countdown: LyricCountdown(
        dotSize: 6,
        dotSpacing: 8,
        spacing: 32,
        color: Color(0xFF88FFDC),
        breathDuration: Duration(milliseconds: 1000),
      ),
      layout: LyricLayoutConfig(
        layoutMode: LyricLayoutMode.fixed,
        lineSpacing: 32,
        translationSpacing: 10,
      ),
      text: LyricTextConfig(
        textStyle: TextStyle(
          fontSize: 30,
          fontWeight: FontWeight.w700,
          height: 1.32,
          color: Color(0x89B2DDD6),
        ),
        activeTextStyle: TextStyle(color: Color(0xD9E7FFFA)),
        translationInheritsTextStyle: false,
        translationTextStyle: TextStyle(
          fontSize: 15,
          height: 1.4,
          color: Color(0x80ACDAD2),
        ),
        activeTranslationTextStyle: TextStyle(color: Color(0xD2CBF5EB)),
      ),
      effects: LyricEffectsConfig(
        highlight: LyricHighlight.solid(Color(0xFF88FFDC), tailFadeWidth: 12),
        edgeFade: LyricEdgeFade.fraction(top: .24, bottom: .24),
        edgeTransform: LyricEdgeTransform(cylinderCurvature: 1),
      ),
      motion: LyricMotionConfig(
        scrollAnimation: LyricScrollAnimation.fixed(
          duration: Duration(milliseconds: 440),
          curve: Curves.easeInOut,
        ),
        lineTransition: LyricLineTransition(
          enterDuration: Duration(milliseconds: 440),
          exitDuration: Duration(milliseconds: 440),
          enterCurve: Curves.easeInOut,
          exitCurve: Curves.easeInOut,
        ),
        jumpScrollThreshold: 1,
      ),
    ),
  ),
  const DemoPreset(
    id: 'vanishing-point',
    name: StudioText('Vanishing Point', '消失点'),
    caption: StudioText('3D · Side view', '3D · 侧向透视'),
    player: PlayerStyle(PlayerArt.cover, PlayButton.tile, ProgressTrack.dial),
    accent: Color(0xFFF6FA83),
    background: [Color(0xFF383B25), Color(0xFF161A12), Color(0xFF0E1114)],
    backdrop: vanishingPointBackdrop,
    preset: LyricPreset(
      text: LyricTextConfig(
        textStyle: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w600,
          height: 1.22,
          color: Color(0xD6EBEED3),
        ),
        activeTextStyle: TextStyle(
          fontSize: 30,
          fontWeight: FontWeight.w800,
          letterSpacing: -.5,
          height: 1.14,
          color: Color(0xD9F8FAE6),
        ),
        translationInheritsTextStyle: false,
        translationTextStyle: TextStyle(
          fontSize: 13,
          height: 1.4,
          color: Color(0xAFF3F6D7),
        ),
        activeTranslationTextStyle: TextStyle(color: Color(0xDEFAFCE6)),
      ),
      layout: LyricLayoutConfig(
        textAlign: TextAlign.start,
        contentAlignment: LyricContentAlignment.start,
        padding: EdgeInsets.symmetric(horizontal: 26),
        activeAnchor: LyricAnchor.fraction(
          .4,
          target: LyricAnchorTarget.mainText,
        ),
        lineSpacing: 22,
        translationSpacing: 6,
      ),
      countdown: LyricCountdown(
        dotSize: 9,
        dotSpacing: 9,
        height: 30,
        spacing: 22,
        color: Color(0xFFF6FA83),
        breathDuration: Duration(milliseconds: 1400),
      ),
      effects: LyricEffectsConfig(
        highlight: LyricHighlight.solid(Color(0xFFF6FA83), tailFadeWidth: 20),
        edgeFade: LyricEdgeFade.fraction(top: .21, bottom: .27),
        edgeTransform: LyricEdgeTransform(rotateY: -11),
      ),
      motion: LyricMotionConfig(
        scrollAnimation: LyricScrollAnimation.fixed(
          duration: Duration(milliseconds: 520),
        ),
        lineTransition: LyricLineTransitions.slideFade,
        lineMotion: LyricLineMotion(
          delay: Duration(milliseconds: 38),
          maxDelay: Duration(milliseconds: 152),
          maxLag: 42,
        ),
        jumpScrollThreshold: 1,
      ),
    ),
  ),
  const DemoPreset(
    id: 'silk-fan',
    name: StudioText('Silk Fan', '折扇'),
    caption: StudioText('3D · Fanned rows', '3D · 扇面舒展'),
    player: PlayerStyle(PlayerArt.none, PlayButton.outline, ProgressTrack.fine),
    accent: Color(0xFFFFDBBF),
    background: [Color(0xFF552F46), Color(0xFF2A192E), Color(0xFF72344B)],
    backdrop: silkFanBackdrop,
    preset: LyricPreset(
      layout: LyricLayoutConfig(
        layoutMode: LyricLayoutMode.fixed,
        textAlign: TextAlign.end,
        contentAlignment: LyricContentAlignment.end,
        padding: EdgeInsets.symmetric(horizontal: 32),
        lineSpacing: 20,
        translationSpacing: 4,
      ),
      text: LyricTextConfig(
        textStyle: TextStyle(
          fontSize: 24,
          fontFamily: 'serif',
          color: Color(0xFFFDC7D6),
          height: 1.22,
        ),
        activeTextStyle: TextStyle(color: Color(0xE6FFECED)),
        translationInheritsTextStyle: false,
        translationTextStyle: TextStyle(
          fontSize: 13,
          height: 1.35,
          color: Color(0xBDFAC4CB),
        ),
        activeTranslationTextStyle: TextStyle(color: Color(0xE6FFE0D6)),
      ),
      countdown: LyricCountdown(
        dotSize: 6,
        dotSpacing: 12,
        spacing: 20,
        direction: LyricCountdownDirection.rightToLeft,
        color: Color(0xFFFFDBBF),
        breathDuration: Duration(milliseconds: 1900),
      ),
      effects: LyricEffectsConfig(
        highlight: LyricHighlight.gradient(
          LinearGradient(colors: [Color(0xFFFFAEC8), Color(0xFFFFE2BD)]),
          tailFadeWidth: 30,
        ),
        edgeFade: LyricEdgeFade.fraction(top: .27, bottom: .27),
        edgeTransform: LyricEdgeTransform(
          rotateZ: -17,
          offsetX: -30,
          scale: .72,
        ),
      ),
      motion: LyricMotionConfig(
        scrollAnimation: LyricScrollAnimation.fixed(
          duration: Duration(milliseconds: 810),
          curve: Curves.easeInOutCubic,
        ),
        lineTransition: LyricLineTransitions.drift,
        jumpScrollThreshold: 1,
      ),
    ),
  ),
  const DemoPreset(
    id: 'vinyl',
    name: StudioText('Vinyl', '黑胶'),
    caption: StudioText('Spinning record · Arc', '唱片自转 · 弧形歌词'),
    player: PlayerStyle(PlayerArt.none, PlayButton.solid, ProgressTrack.fine),
    accent: Color(0xFFFFD59C),
    background: [Color(0xFF713C31), Color(0xFF38232B), Color(0xFF17161F)],
    preset: LyricPreset(
      layout: LyricLayoutConfig(
        layoutMode: LyricLayoutMode.fixed,
        textAlign: TextAlign.start,
        contentAlignment: LyricContentAlignment.start,
        padding: EdgeInsets.symmetric(horizontal: 16),
        lineSpacing: 16,
        translationSpacing: 4,
      ),
      text: LyricTextConfig(
        textStyle: TextStyle(
          fontSize: 17,
          height: 1.22,
          fontWeight: FontWeight.w600,
          color: Color(0xA6FFE7D8),
        ),
        activeTextStyle: TextStyle(color: Color(0xEDFFF9F0)),
        translationInheritsTextStyle: false,
        translationTextStyle: TextStyle(
          fontSize: 11,
          height: 1.32,
          color: Color(0x85FFE1CF),
        ),
        activeTranslationTextStyle: TextStyle(color: Color(0xD9FFE7D0)),
      ),
      countdown: LyricCountdown(
        dotSize: 6,
        dotSpacing: 9,
        spacing: 16,
        color: Color(0xFFFFD59C),
        breathDuration: Duration(milliseconds: 1600),
      ),
      effects: LyricEffectsConfig(
        highlight: LyricHighlight.solid(Color(0xFFFFD59C), tailFadeWidth: 16),
        edgeFade: LyricEdgeFade.fraction(top: .2, bottom: .2),
        edgeTransform: LyricEdgeTransform(
          rotateZ: 10,
          rotateFade: true,
          offsetX: -54,
          scale: .8,
        ),
      ),
      motion: LyricMotionConfig(
        scrollAnimation: LyricScrollAnimation.fixed(
          duration: Duration(milliseconds: 540),
          curve: Curves.easeInOutCubic,
        ),
        lineTransition: LyricLineTransitions.classic,
        jumpScrollThreshold: 1,
      ),
    ),
  ),
  DemoPreset(
    id: 'afterglow',
    name: const StudioText('Afterglow', '暮海'),
    caption: const StudioText('Camera · Sunset', '运镜 · 落日余晖'),
    player: const PlayerStyle(
      PlayerArt.none,
      PlayButton.glow,
      ProgressTrack.fine,
    ),
    accent: const Color(0xFFFFDEA9),
    background: const [Color(0xFF944E47), Color(0xFF271E34)],
    backdrop: afterglowBackdrop,
    preset: spatialPreset.copyWith(
      effects: spatialPreset.effects.copyWith(
        camera: const LyricCamera.spatial(
          showLines: false,
          lineColor: Color(0xFFFFDEA9),
          lineWidthFactor: .65,
          lineOpacity: .65,
        ),
        highlight: const LyricHighlight.solid(
          Color(0xFFFFDEA9),
          tailFadeWidth: 34,
        ),
      ),
      layout: spatialPreset.layout.copyWith(
        activeAnchor: const LyricAnchor.fraction(.35),
        translationSpacing: 12,
      ),
      text: spatialPreset.text.copyWith(
        activeTextStyle: const TextStyle(
          fontSize: 35,
          fontFamily: 'serif',
          fontStyle: FontStyle.italic,
          height: 1.22,
          color: Color(0xDAFFF0EA),
        ),
        translationTextStyle: const TextStyle(
          fontSize: 14,
          letterSpacing: 1.35,
          color: Color(0xF5FFEDDF),
        ),
      ),
      countdown: spatialPreset.countdown.copyWith(
        dotSize: 5,
        dotSpacing: 16,
        color: const Color(0xFFFFDEA9),
        breathDuration: const Duration(milliseconds: 2400),
      ),
    ),
  ),
  DemoPreset(
    id: 'moss',
    name: const StudioText('Moss', '苔原'),
    libraryName: 'moss',
    player: const PlayerStyle(PlayerArt.cover, PlayButton.solid),
    accent: const Color(0xFFD5EDAD),
    background: const [Color(0xFF273E36), Color(0xFF101F1C)],
    preset: LyricPresets.moss,
  ),
  DemoPreset(
    id: 'aurora',
    name: const StudioText('Aurora', '极光'),
    libraryName: 'aurora',
    player: const PlayerStyle(PlayerArt.none, PlayButton.solid),
    accent: const Color(0xFF90E9EE),
    background: const [Color(0xFF283957), Color(0xFF17172E)],
    preset: LyricPresets.aurora,
  ),
  DemoPreset(
    id: 'cascade',
    name: const StudioText('Cascade', '瀑布'),
    libraryName: 'cascade',
    player: const PlayerStyle(
      PlayerArt.cover,
      PlayButton.outline,
      ProgressTrack.blocks,
    ),
    accent: const Color(0xFF9BDCEB),
    background: const [Color(0xFF294752), Color(0xFF17272F)],
    preset: LyricPresets.cascade,
  ),
  DemoPreset(
    id: 'pulse',
    name: const StudioText('Pulse', '跃动'),
    libraryName: 'pulse',
    player: const PlayerStyle(
      PlayerArt.disc,
      PlayButton.solid,
      ProgressTrack.pulse,
    ),
    accent: const Color(0xFFFFBE98),
    background: const [Color(0xFF633E3D), Color(0xFF2C2029)],
    preset: LyricPresets.pulse,
  ),
  DemoPreset(
    id: 'editorial',
    name: const StudioText('Editorial', '字刊'),
    player: const PlayerStyle(
      PlayerArt.cover,
      PlayButton.tile,
      ProgressTrack.fine,
    ),
    accent: const Color(0xFFFFD2AD),
    background: const [Color(0xFF583F36), Color(0xFF291F20)],
    preset: _editorial.copyWith(
      effects: _editorial.effects.copyWith(
        highlight: const LyricHighlight.none(),
      ),
      motion: _editorial.motion.copyWith(
        lineTransition: LyricLineTransitions.paper,
      ),
    ),
  ),
  DemoPreset(
    id: 'cinema',
    name: const StudioText('Cinema', '银幕'),
    libraryName: 'cinema',
    player: const PlayerStyle(
      PlayerArt.none,
      PlayButton.solid,
      ProgressTrack.fine,
    ),
    accent: const Color(0xFFE9D9B4),
    background: const [Color(0xFF393A38), Color(0xFF171B1C)],
    preset: LyricPresets.cinema,
  ),
  DemoPreset(
    id: 'neon',
    name: const StudioText('Neon', '霓虹'),
    player: const PlayerStyle(
      PlayerArt.none,
      PlayButton.glow,
      ProgressTrack.pulse,
    ),
    accent: const Color(0xFFF4A3EB),
    background: const [Color(0xFF432346), Color(0xFF211B32)],
    preset: _neon.copyWith(
      effects: _neon.effects.copyWith(
        highlight: const LyricHighlight.gradient(
          LinearGradient(colors: [Color(0xFFF49AFF), Color(0xFF8CEEFF)]),
          tailFadeWidth: 16,
        ),
      ),
      motion: _neon.motion.copyWith(
        scrollAnimation: const LyricScrollAnimation.fixed(
          duration: Duration(milliseconds: 650),
          curve: Curves.easeOutCubic,
        ),
        lineTransition: LyricLineTransitions.zoom,
      ),
    ),
  ),
  DemoPreset(
    id: 'letter',
    name: const StudioText('Letter', '来信'),
    player: const PlayerStyle(
      PlayerArt.none,
      PlayButton.plain,
      ProgressTrack.fine,
    ),
    accent: const Color(0xFFF2C2B2),
    background: const [Color(0xFF54414A), Color(0xFF29232F)],
    preset: _letter.copyWith(
      motion: _letter.motion.copyWith(
        lineTransition: LyricLineTransitions.pendulum,
      ),
    ),
  ),
  DemoPreset(
    id: 'terminal',
    name: const StudioText('Terminal', '频率'),
    player: const PlayerStyle(
      PlayerArt.none,
      PlayButton.tile,
      ProgressTrack.blocks,
    ),
    accent: const Color(0xFFB5F58A),
    background: const [Color(0xFF263C32), Color(0xFF121F1C)],
    preset: _terminal.copyWith(
      text: _terminal.text.copyWith(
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
      ),
      motion: _terminal.motion.copyWith(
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
  ),
  DemoPreset(
    id: 'float',
    name: const StudioText('Drift', '浮游'),
    libraryName: 'drift',
    player: const PlayerStyle(PlayerArt.none, PlayButton.outline),
    accent: const Color(0xFFD6D3FC),
    background: const [Color(0xFF3B405E), Color(0xFF222738)],
    preset: LyricPresets.drift,
  ),
];
