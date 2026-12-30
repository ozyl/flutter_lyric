// @dart=3.8

import 'package:flutter/material.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric_example/demo_line_transitions.dart';
import 'package:flutter_lyric_example/demo_presets.dart';
import 'package:flutter_lyric_example/preset_export.dart';
import 'package:flutter_lyric_example/scroll_tuning.dart';
import 'package:flutter_lyric_example/studio_state.dart';
import 'package:flutter_test/flutter_test.dart';

// Release builds can strip FontWeight.toString and inherit Object.toString.
class _ReleaseWeight implements FontWeight {
  const _ReleaseWeight(this.value);
  @override
  final int value;
  @override
  int get index => value ~/ 100 - 1;
}

void main() {
  test('font weight literals do not depend on debug strings', () {
    final demo = demoPresets.first;
    for (final weight in [...FontWeight.values, const _ReleaseWeight(650)]) {
      final preset = demo.preset.copyWith(
        text: demo.preset.text.copyWith(
          textStyle: TextStyle(fontWeight: _ReleaseWeight(weight.value)),
        ),
      );
      final literal = weight.value == 650
          ? 'FontWeight(650)'
          : 'FontWeight.w${weight.value}';
      expect(exportPreset(demo, preset), contains('fontWeight: $literal'));
    }
  });

  test('float mode is included in exported word effects', () {
    final demo = demoPresets.singleWhere((v) => v.id == 'apple-music');
    final preset = demo.preset.copyWith(
      motion: demo.preset.motion.copyWith(
        wordEffects: const LyricWordEffects(
          floatAmplitude: 1.4,
          floatMode: LyricFloatMode.all,
          simulateTiming: true,
        ),
      ),
    );
    expect(
      exportPreset(demo, preset),
      contains('floatMode: LyricFloatMode.all'),
    );
  });

  test('countdown exports all Canvas dot settings', () {
    final demo = demoPresets.first;
    final preset = demo.preset.copyWith(
      countdown: const LyricCountdown(
        showDotsInActiveLine: true,
        dotDuration: Duration(seconds: 4),
        dotCount: 5,
        direction: LyricCountdownDirection.rightToLeft,
        breathDuration: Duration(milliseconds: 1250),
        dotSize: 9,
        dotSpacing: 7,
        color: Color(0xFF112233),
        inactiveColor: Color(0x33445566),
        height: 30,
        spacing: 18,
      ),
    );
    final code = exportPreset(demo, preset);
    for (final field in [
      'countdown: LyricCountdown(',
      'enabled: true',
      'showDotsInActiveLine: true',
      'dotDuration: Duration(milliseconds: 4000)',
      'dotCount: 5',
      'direction: LyricCountdownDirection.rightToLeft',
      'breathDuration: Duration(milliseconds: 1250)',
      'dotSize: 9.0',
      'dotSpacing: 7.0',
      'color: const Color(0xFF112233)',
      'inactiveColor: const Color(0x33445566)',
      'height: 30.0',
      'spacing: 18.0',
    ]) {
      expect(code, contains(field));
    }
    expect(
      exportPreset(
        demo,
        preset.copyWith(countdown: preset.countdown.copyWith(enabled: false)),
      ),
      contains('enabled: false'),
    );
  });

  test('every gallery style exports using public APIs only', () {
    for (final demo in demoPresets) {
      expect(demo.preset.countdown.enabled, isTrue);
      expect(demo.preset.countdown.color, isNotNull);
      expect(
        demo.preset.countdown.direction,
        LyricCountdownDirection.rightToLeft,
        reason: demo.id,
      );
      expect(
        demo.preset.showsCountdownDots,
        demo.preset.displayMode == LyricDisplayMode.scrollable,
        reason: demo.id,
      );
      final code = exportPreset(demo, demo.preset);
      expect(
        code,
        contains("import 'package:flutter_lyric/flutter_lyric.dart';"),
      );
      if (demo.libraryName != null) {
        expect(
          code,
          contains('final lyricPreset = LyricPresets.${demo.libraryName};'),
        );
        expect(code, isNot(contains('package:flutter/material.dart')));
      } else {
        final declaration = demo.id == 'terminal' ? 'final' : 'const';
        expect(
          code,
          contains('$declaration lyricPreset = LyricPreset('),
          reason: demo.id,
        );
        expect(code, isNot(contains('LyricPresets.')));
        expect(code, isNot(contains('ExamplePresets.')));
        expect(
          code,
          contains('direction: LyricCountdownDirection.rightToLeft'),
        );
        expect(code, contains('showDotsInActiveLine: false'));
        expect(code, isNot(matches(RegExp(r'clear[A-Z]\w+:'))));
      }
      expect(code, contains('preset: lyricPreset'));
      expect(code, isNot(contains('flutter_lyric_example')));
      expect(code, isNot(contains('Instance of')));
    }
    expect(
      exportPreset(
        demoPresets.singleWhere((v) => v.id == 'aurora'),
        LyricPresets.aurora.copyWith(
          layout: LyricPresets.aurora.layout.copyWith(lineSpacing: 40),
        ),
      ),
      isNot(contains("import 'package:flutter/material.dart';")),
    );
    final terminal = demoPresets.singleWhere((v) => v.id == 'terminal');
    expect(
      exportPreset(terminal, terminal.preset),
      contains('fontFamily: "monospace"'),
    );
    expect(
      exportPreset(terminal, terminal.preset),
      contains('LyricLineTransitions.step.copyWith('),
    );
  });

  test('Curved 3D and Spatial export standalone configurations', () {
    for (final id in ['curved-3d', 'spatial']) {
      final demo = demoPresets.singleWhere((item) => item.id == id);
      expect(demo.libraryName, isNull);
      final preset = demo.preset;
      expect(preset.countdown.spacing, preset.layout.lineSpacing);
      final code = exportPreset(demo, preset);
      expect(code, contains('const lyricPreset = LyricPreset('));
      expect(code, contains('effects: LyricEffectsConfig('));
      expect(code, contains(id == 'spatial' ? 'camera:' : 'edgeTransform:'));
      expect(code, isNot(contains('selectedTextColor:')));
      expect(code, isNot(contains('selectedTranslationTextColor:')));
      if (id == 'spatial') {
        expect(code, contains('displayMode: LyricDisplayMode.activeLine'));
        expect(code, contains('lineTransition: LyricLineTransitions.none'));
        expect(code, contains('interactive: false'));
        expect(code, contains('resumeDelay: null'));
      } else {
        expect(code, contains('layoutMode: LyricLayoutMode.fixed'));
        expect(code, contains('lineTransition: LyricLineTransitions.fade'));
      }
    }
  });

  test('Studio exports the defining 3D and camera settings', () {
    String code(String id) {
      final demo = demoPresets.singleWhere((item) => item.id == id);
      return exportPreset(demo, demo.preset);
    }

    final reel = code('reel');
    expect(reel, contains('displayMode: LyricDisplayMode.activeLine'));
    expect(reel, contains('LyricEdgeTransform(cylinderCurvature: 1.0)'));
    expect(reel, contains('layoutMode: LyricLayoutMode.fixed'));
    expect(reel, contains('lineTransition: LyricLineTransition('));
    for (final phase in ['enter', 'exit']) {
      expect(reel, contains('${phase}Duration: Duration(milliseconds: 440)'));
      expect(reel, contains('${phase}Curve: Curves.easeInOut'));
    }
    expect(code('vanishing-point'), contains('rotateY: -11.0'));
    final fan = code('silk-fan');
    expect(fan, contains('TextAlign.end'));
    expect(fan, contains('rotateZ:'));
    expect(fan, contains('offsetX:'));
    expect(code('afterglow'), contains('showLines: false'));
    final prism = code('prism');
    expect(prism, isNot(contains('showLines: false')));
    expect(prism, contains('showLineLights: false'));
  });

  test('Mist retains its styling when edits restore constructor defaults', () {
    final mist = demoPresets.singleWhere((demo) => demo.isMist);
    final code = exportPreset(
      mist,
      mist.preset.copyWith(
        holdLastLine: false,
        text: mist.preset.text.copyWith(showTranslation: true),
      ),
    );
    final original = exportPreset(mist, mist.preset);
    expect(original, contains('holdLastLine: true'));
    expect(original, contains('showTranslation: false'));
    expect(code, contains('const lyricPreset = LyricPreset('));
    expect(code, isNot(contains('holdLastLine:')));
    expect(code, isNot(contains('showTranslation:')));
    expect(code, contains('fontSize: 56.0'));
    expect(code, contains('lineTransition: LyricLineTransitions.mist'));
    expect(code, contains('resumeDelay: null'));
  });

  test(
    'standalone code uses final for runtime values and const for defaults',
    () {
      final moss = demoPresets.singleWhere((v) => v.id == 'moss');
      final defaults = exportPreset(moss, const LyricPreset());
      expect(defaults, contains('const lyricPreset = LyricPreset();'));
      expect(defaults, isNot(contains('package:flutter/material.dart')));
      final preset = moss.preset;
      for (final (draft, expression) in [
        (
          preset.copyWith(
            motion: preset.motion.copyWith(
              scrollAnimation: LyricScrollAnimation.byDistance(
                durations: {80: const Duration(milliseconds: 300)},
              ),
            ),
          ),
          'LyricScrollAnimation.byDistance(',
        ),
        (
          preset.copyWith(
            text: preset.text.copyWith(
              selectedTextColor: const Color(
                0xFF112233,
              ).withValues(red: .12345),
            ),
          ),
          '.withValues(',
        ),
      ]) {
        final code = exportPreset(moss, draft);
        expect(code, contains('final lyricPreset = LyricPreset('));
        expect(code, contains(expression));
      }
    },
  );

  test('Aurora can opt back into Orbit with a motion-only edit', () {
    final aurora = demoPresets.singleWhere((v) => v.id == 'aurora');
    final preset = aurora.preset;
    final code = exportPreset(
      aurora,
      preset.copyWith(
        motion: preset.motion.copyWith(
          lineTransition: LyricLineTransitions.orbit,
        ),
      ),
    );
    expect(
      code,
      contains('''final lyricPreset = LyricPresets.aurora.copyWith(
  motion: LyricPresets.aurora.motion.copyWith(
    lineTransition: LyricLineTransitions.orbit,
  ),
);'''),
    );
  });

  test('clearing a jump threshold keeps the base motion settings', () {
    final demo = demoPresets.singleWhere((item) => item.id == 'apple-music');
    final base = demo.preset;
    final edited = base.copyWith(
      motion: base.motion.copyWith(clearJumpScrollThreshold: true),
    );
    expect(
      exportPreset(demo, edited),
      contains('''motion: LyricPresets.appleMusic.motion.copyWith(
    clearJumpScrollThreshold: true,
  ),'''),
    );
  });

  test(
    'edits retain precision, nullable clears and distance-based scrolling',
    () {
      final demo = demoPresets.singleWhere((v) => v.id == 'aurora');
      final color = const Color(0xFFF49AFF).withValues(alpha: .4137);
      final preset = demo.preset.copyWith(
        text: demo.preset.text.copyWith(
          activeTextStyle: demo.preset.text.activeTextStyle.copyWith(
            color: color,
            fontSize: 37.125,
          ),
          clearSelectedTextColor: true,
        ),
        interaction: demo.preset.interaction.copyWith(clearResumeDelay: true),
        layout: demo.preset.layout.copyWith(
          activeAnchor: const LyricAnchor.pixels(
            123.5,
            target: LyricAnchorTarget.translationText,
          ),
        ),
        motion: demo.preset.motion.copyWith(
          scrollAnimation: tuneScroll(
            LyricScrollAnimation.byDistance(
              durations: {
                50: const Duration(milliseconds: 200),
                200: const Duration(milliseconds: 800),
              },
            ),
            milliseconds: 300,
            curve: Curves.easeOutBack,
          ),
        ),
      );
      final code = exportPreset(demo, preset);
      for (final group in ['text', 'layout', 'motion', 'interaction']) {
        expect(code, contains('$group: LyricPresets.aurora.$group.copyWith('));
      }
      expect(code, isNot(contains('effects:')));
      expect(code, contains('fontSize: 37.125'));
      expect(code, contains('const Color.fromRGBO(244, 154, 255, 0.4137)'));
      expect(code, isNot(contains('.withValues(')));
      expect(code, contains('clearResumeDelay: true'));
      expect(code, contains('clearSelectedTextColor: true'));
      expect(
        code,
        contains(
          'LyricAnchor.pixels(123.5, target: LyricAnchorTarget.translationText)',
        ),
      );
      expect(code, contains('50.0: Duration(milliseconds: 300)'));
      expect(code, contains('200.0: Duration(milliseconds: 1200)'));
      expect(code, contains('curve: Curves.easeOutBack'));
    },
  );

  test('every transition exports after retiming in both display modes', () {
    for (final mode in LyricDisplayMode.values) {
      for (final item in demoLineTransitions) {
        final base = demoPresets.first.preset;
        final preset = base.copyWith(
          displayMode: mode,
          motion: base.motion.copyWith(
            lineTransition: item
                .forMode(mode)
                .copyWith(
                  enterDuration: const Duration(milliseconds: 321),
                  exitDuration: const Duration(milliseconds: 456),
                ),
          ),
        );
        final code = exportPreset(demoPresets.first, preset);
        expect(code, contains('LyricLineTransitions.'), reason: item.name);
        if (preset.motion.lineTransition.enabled) {
          expect(code, contains('enterDuration: Duration(milliseconds: 321)'));
          expect(code, contains('exitDuration: Duration(milliseconds: 456)'));
        }
      }
    }
  });

  test('unsupported application code is never silently dropped', () {
    final demo = demoPresets.first;
    const mist = LyricLineTransitions.mist;
    final custom = LyricLineTransition.custom(
      null,
      effects: mist.effects,
      maxDisplacement: mist.maxDisplacement,
      maxBlurSigma: mist.maxBlurSigma,
      maxScale: mist.maxScale,
    );
    final draft = demo.preset.copyWith(
      motion: demo.preset.motion.copyWith(lineTransition: custom),
    );
    final state = StudioState()..update(draft);
    addTearDown(state.dispose);
    expect(state.selectedTransition, isNull);
    expect(() => exportPreset(demo, draft), throwsUnsupportedError);
    expect(
      () => exportPreset(
        demo,
        demo.preset.copyWith(emptyBuilder: (_) => const SizedBox()),
      ),
      throwsUnsupportedError,
    );
    expect(
      () => exportPreset(
        demo,
        demo.preset.copyWith(
          motion: demo.preset.motion.copyWith(
            scrollAnimation: LyricScrollAnimation.custom(
              (_) => const LyricAnimation(duration: Duration.zero),
            ),
          ),
        ),
      ),
      throwsUnsupportedError,
    );
    expect(
      () => exportPreset(
        demo,
        demo.preset.copyWith(
          text: demo.preset.text.copyWith(
            textStyle: demo.preset.text.textStyle.copyWith(
              decoration: TextDecoration.underline,
            ),
          ),
        ),
      ),
      throwsUnsupportedError,
    );
  });
}
