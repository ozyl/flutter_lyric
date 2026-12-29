import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric/src/view/lyric_view_session.dart';
import 'package:flutter_lyric/src/view/lyric_viewport.dart';
import 'package:flutter_lyric/src/rendering/lyric_layout.dart';
import 'package:flutter_lyric/src/rendering/lyric_word_layout.dart';
import 'package:flutter_lyric/src/rendering/resolved_preset.dart';
import 'test_support.dart' as support;

const _apple = LyricPresets.appleMusic;

// Keep Apple Music's wrapping and timing, with deterministic fonts and no motion.
final quiet = _apple.copyWith(
  text: _apple.text.copyWith(
    textStyle: const TextStyle(
        fontFamily: 'Ahem', fontSize: 24, color: Color(0x66808080)),
    translationTextStyle: const TextStyle(fontFamily: 'Ahem', fontSize: 12),
  ),
  motion: _apple.motion.copyWith(
    scrollAnimation: const LyricScrollAnimation.none(),
    lineTransition: LyricLineTransitions.appleMusic
        .copyWith(enterDuration: Duration.zero, exitDuration: Duration.zero),
    lineMotion: _apple.motion.lineMotion.copyWith(waveAmplitude: 0, maxLag: 0),
    wordEffects: _apple.motion.wordEffects.copyWith(lift: 0, floatAmplitude: 0),
  ),
  effects: _apple.effects.copyWith(
    edgeFade: const LyricEdgeFade.none(),
    distanceBlur: _apple.effects.distanceBlur.copyWith(maxSigma: 0),
  ),
  interaction: _apple.interaction.copyWith(clearResumeDelay: true),
);

final unscaled = quiet.copyWith(
  motion: quiet.motion.copyWith(
    lineTransition: const LyricLineTransition.effects(
        [LyricLineEffect.fade(.45)],
        enterDuration: Duration.zero, exitDuration: Duration.zero),
  ),
);

// Count explicit offscreen surfaces without invoking the host raster backend.
class LayerCountingCanvas implements Canvas {
  int layers = 0;
  @override
  void saveLayer(Rect? bounds, Paint paint) => layers++;
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

LyricViewSession session(WidgetTester tester) => tester
    .renderObject<RenderLyricViewport>(find.byType(LyricViewport).first)
    .session;

Widget host(LyricController controller,
        {LyricPreset? preset,
        ValueChanged<LyricLineDetails>? onTap,
        bool reduced = false,
        bool enabled = true,
        Object? id,
        bool compare = false,
        ValueChanged<LyricLineDetails?>? onSelection,
        double textScale = 1,
        TextDirection direction = TextDirection.ltr}) =>
    MediaQuery(
      data: MediaQueryData(
          disableAnimations: reduced,
          // ignore: deprecated_member_use
          textScaleFactor: textScale),
      child: Directionality(
          textDirection: direction,
          child: Center(
            child: SizedBox(
                width: 400,
                height: 360,
                child: TickerMode(
                  enabled: enabled,
                  child: Row(children: [
                    Expanded(
                        child: LyricView(
                            controller: controller,
                            preset: preset ?? quiet,
                            viewId: id,
                            onLineTap: onTap,
                            onSelectionChanged: onSelection)),
                    if (compare)
                      Expanded(
                          child: LyricView(
                              controller: controller,
                              viewId: 'ordinary',
                              preset: support.quietPreset)),
                  ]),
                )),
          )),
    );

// Preserve the original Apple regression assertions against the shared layout.
LyricLayout appleLayout(
        LyricDocument document, LyricPreset preset, double width) =>
    LyricLayout.compute(document, ResolvedPreset(preset), Size(width, 360));

extension AppleLayoutAssertions on LyricLayout {
  List<LyricWordLine> get lines =>
      List.generate(metrics.length, (i) => wordLine(i + firstIndex, true));
  double get height => contentHeight(-1);
  double offsetFor(int index, LyricAnchor anchor, double height) =>
      lineTop(index, -1) +
      anchorOffsetY(index, true, anchor.target) -
      anchor.resolve(height);
}
