// @dart=3.8

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric_example/demo_presets.dart';
import 'package:flutter_lyric_example/edit_preset.dart';
import 'package:flutter_lyric_example/preset_export.dart';
import 'package:flutter_lyric_example/studio_localizations.dart';
import 'package:flutter_lyric_example/studio_state.dart';
import 'package:flutter_lyric_example/studio_theme.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<StudioState> mount(
    WidgetTester tester,
    Size size, {
    Locale? locale = const Locale('zh'),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final state = StudioState();
    addTearDown(state.dispose);
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        supportedLocales: studioLocales,
        localizationsDelegates: studioDelegates,
        theme: studioTheme(),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 360,
              child: ListenableBuilder(
                listenable: state,
                builder: (_, _) => EditPreset(state: state),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return state;
  }

  for (final size in [const Size(320, 568), const Size(1440, 1000)]) {
    testWidgets(
      'copy stays accessible across tabs and exports the current draft at $size',
      (tester) async {
        String? copied;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copied = call.arguments['text'] as String;
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        final state = await mount(tester, size);
        state.update(
          state.preset.copyWith(
            layout: state.preset.layout.copyWith(lineSpacing: 37.5),
          ),
        );
        await tester.pumpAndSettle();
        for (var tab = 0; tab < 4; tab++) {
          await tester.tap(find.byKey(ValueKey('inspector-tab-$tab')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('copy-preset')));
          await tester.pumpAndSettle();
          expect(
            copied,
            exportPreset(state.selected, state.preset, chinese: true),
          );
          expect(copied, contains('lineSpacing: 37.5'));
        }
        for (final change in [
          state.undo,
          state.redo,
          state.reset,
          () => state.select(demoPresets.singleWhere((p) => p.id == 'spatial')),
        ]) {
          change();
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('copy-preset')));
          await tester.pumpAndSettle();
          expect(
            copied,
            exportPreset(state.selected, state.preset, chinese: true),
          );
        }
        await tester.tap(find.byTooltip('查看接入代码'));
        await tester.pumpAndSettle();
        expect(find.text('应用到你的项目'), findsOneWidget);
        expect(
          tester
              .widget<SelectableText>(find.byKey(const ValueKey('preset-code')))
              .data,
          copied,
        );
        await tester.tap(find.text('复制代码'));
        await tester.pumpAndSettle();
        expect(
          copied,
          exportPreset(state.selected, state.preset, chinese: true),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'English inspector edits a transition and previews the draft on a phone',
    (tester) async {
      final state = await mount(
        tester,
        const Size(320, 568),
        locale: const Locale('en'),
      );
      expect(find.text('Font size'), findsOneWidget);
      expect(
        find.byTooltip('LyricPreset.text.textStyle.fontSize'),
        findsOneWidget,
      );
      await tester.tap(find.text('Layout'));
      await tester.pumpAndSettle();
      expect(find.text('Fixed wrapping'), findsOneWidget);
      await tester.tap(find.text('Motion'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Slide + fade'));
      await tester.pumpAndSettle();
      expect(
        state.preset.motion.lineTransition,
        LyricLineTransitions.slideFade,
      );
      await tester.tap(find.text('Input'));
      await tester.pumpAndSettle();
      expect(find.text('Line selection'), findsOneWidget);
      expect(find.text('Copy config'), findsOneWidget);
      await tester.tap(find.byTooltip('View code'));
      await tester.pumpAndSettle();
      expect(find.text('Use in your app'), findsOneWidget);
      final preview = tester.widget<SelectableText>(
        find.byKey(const ValueKey('preset-code')),
      );
      expect(preview.data, exportPreset(state.selected, state.preset));
      expect(preview.data, contains('LyricLineTransitions.slideFade'));
      expect(tester.takeException(), isNull);
    },
  );

  test('a delayed slider finish cannot close a newer gesture', () async {
    final state = StudioState();
    addTearDown(state.dispose);
    final first = state.beginGesture();
    final delayed = Future.microtask(first.end);
    final next = state.beginGesture();
    await delayed;
    expect(next.active, isTrue);
    next.end();
  });

  testWidgets('changing anchor units cancels the old slider updates', (
    tester,
  ) async {
    final state = await mount(tester, const Size(400, 1000));
    await tester.tap(find.byKey(const ValueKey('inspector-tab-1')));
    await tester.pumpAndSettle();
    final original = state.preset;
    final slider = find.byKey(const ValueKey('slider-activeAnchorPosition'));
    await tester.scrollUntilVisible(slider, 150);
    await Scrollable.ensureVisible(tester.element(slider), alignment: .5);
    await tester.pumpAndSettle();
    final drag = await tester.startGesture(tester.getCenter(slider));
    await drag.moveBy(const Offset(45, 0));
    await tester.pump();
    final moved = state.preset;
    expect(moved, isNot(original));
    await tester.tap(
      find.byKey(const ValueKey('choice-activeAnchorUnit-false')),
    );
    await tester.pump();
    expect(slider, findsOneWidget);
    await drag.moveBy(const Offset(40, 0));
    await drag.up();
    await tester.pump();
    expect(state.preset.layout.activeAnchor.position, 160);
    state.undo();
    expect(state.preset, moved);
    state.undo();
    expect(state.preset, original);
    expect(state.canUndo, isFalse);
  });

  testWidgets('hiding a held translation slider leaves two undoable edits', (
    tester,
  ) async {
    final state = await mount(tester, const Size(400, 1000));
    final original = state.preset;
    final slider = find.byKey(const ValueKey('slider-translationFontSize'));
    await tester.scrollUntilVisible(slider, 150);
    await Scrollable.ensureVisible(tester.element(slider), alignment: .5);
    await tester.pumpAndSettle();
    expect(slider.hitTestable(), findsOneWidget);
    final drag = await tester.startGesture(tester.getCenter(slider));
    await drag.moveBy(const Offset(45, 0));
    await tester.pump();
    final resized = state.preset;
    expect(resized, isNot(original));
    await tester.tap(find.byKey(const ValueKey('toggle-showTranslation')));
    await tester.pump();
    expect(slider, findsNothing);
    await drag.up();
    await tester.pump();
    expect(state.gestureStart, isNull);
    state.undo();
    expect(state.preset, resized);
    state.undo();
    expect(state.preset, original);
    expect(state.canUndo, isFalse);
  });

  testWidgets('Mist exports translation visibility and adjusted focus timing', (
    tester,
  ) async {
    final state = await mount(tester, const Size(400, 1000));
    state.select(demoPresets.singleWhere((p) => p.id == 'mist'));
    await tester.pumpAndSettle();
    final toggle = find.byKey(const ValueKey('toggle-showTranslation'));
    await tester.scrollUntilVisible(toggle, 150);
    expect(tester.widget<Switch>(toggle).value, isFalse);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(state.preset.text.showTranslation, isTrue);
    await tester.tap(find.text('动效'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('choice-lineTransition-mist')),
      findsOneWidget,
    );
    final slider = find.byKey(const ValueKey('slider-enterDuration'));
    await tester.scrollUntilVisible(slider, 300);
    tester.widget<Slider>(slider).onChanged!(600);
    await tester.pumpAndSettle();
    final code = exportPreset(state.selected, state.preset);
    expect(code, contains('final lyricPreset = LyricPreset('));
    expect(code, isNot(contains('showTranslation:')));
    expect(code, contains('LyricLineTransitions.mist.copyWith('));
    expect(code, contains('enterDuration: Duration(milliseconds: 600)'));
    state.reset();
    expect(
      exportPreset(state.selected, state.preset),
      contains('const lyricPreset = LyricPreset('),
    );
  });

  testWidgets('single-line presets can hold the last lyric through the outro', (
    tester,
  ) async {
    final state = await mount(tester, const Size(320, 568));
    await tester.tap(find.text('布局'));
    await tester.pumpAndSettle();
    final toggle = find.byKey(const ValueKey('toggle-holdLastLine'));
    expect(toggle, findsNothing);
    for (final (id, hold) in [('mist', true), ('spatial', false)]) {
      state.select(demoPresets.singleWhere((p) => p.id == id));
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(toggle).value, hold);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(state.preset.holdLastLine, !hold);
      expect(
        exportPreset(state.selected, state.preset),
        hold
            ? isNot(contains('holdLastLine:'))
            : contains('holdLastLine: true'),
      );
      state.undo();
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(toggle).value, hold);
      expect(
        exportPreset(state.selected, state.preset),
        hold
            ? contains('holdLastLine: true')
            : isNot(contains('holdLastLine:')),
      );
    }
  });

  testWidgets('Mist exposes and exports the full-line float controls', (
    tester,
  ) async {
    final state = await mount(tester, const Size(400, 1000));
    state.select(demoPresets.singleWhere((p) => p.id == 'mist'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('动效'));
    await tester.pumpAndSettle();
    final amplitude = find.byKey(const ValueKey('slider-floatAmplitude'));
    await tester.scrollUntilVisible(amplitude, 200);
    await tester.pumpAndSettle();
    expect(find.text('当前句全部文字').hitTestable(), findsOneWidget);
    expect(find.text('1570 ms'), findsOneWidget);
    final period = find.byKey(const ValueKey('slider-floatPeriod'));
    final slider = tester.widget<Slider>(period);
    expect(slider.value, 1570);
    slider.onChanged!(1800);
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(period).value, 1800);
    final code = exportPreset(state.selected, state.preset);
    expect(code, contains('floatAmplitude: 1.6'));
    expect(code, contains('floatMode: LyricFloatMode.all'));
    expect(code, contains('floatPeriod: Duration(milliseconds: 1800)'));
    expect(code, contains('floatStagger: Duration(milliseconds: 105)'));
  });

  testWidgets('an open code preview follows the system locale', (tester) async {
    final dispatcher = tester.binding.platformDispatcher;
    addTearDown(dispatcher.clearLocalesTestValue);
    dispatcher.localesTestValue = const [Locale('en')];
    final state = await mount(tester, const Size(320, 568), locale: null);
    await tester.tap(find.byTooltip('View code'));
    await tester.pumpAndSettle();
    expect(find.text('Use in your app'), findsOneWidget);
    dispatcher.localesTestValue = const [Locale('zh', 'CN')];
    await tester.pumpAndSettle();
    expect(find.text('应用到你的项目'), findsOneWidget);
    final preview = tester.widget<SelectableText>(
      find.byKey(const ValueKey('preset-code')),
    );
    expect(
      preview.data,
      exportPreset(state.selected, state.preset, chinese: true),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a collapsed landscape editor keeps the actions reachable', (
    tester,
  ) async {
    final state = await mount(
      tester,
      const Size(540, 100),
      locale: const Locale('en'),
    );
    state.update(
      state.preset.copyWith(
        layout: state.preset.layout.copyWith(lineSpacing: 42),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Reset'), 30);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(state.preset, state.selected.preset);
    expect(tester.takeException(), isNull);
  });

  testWidgets('layout explains wrapping and reveals the public API field', (
    tester,
  ) async {
    final state = await mount(tester, const Size(400, 1000));
    await tester.tap(find.byKey(const ValueKey('inspector-tab-1')));
    await tester.pumpAndSettle();
    expect(find.text('随字号重新换行'), findsOneWidget);
    expect(find.text('保持换行位置'), findsOneWidget);
    await tester.tap(find.text('随字号重新换行'));
    await tester.pumpAndSettle();
    expect(state.preset.layout.layoutMode, LyricLayoutMode.dualStyle);
    expect(find.textContaining('同一句可能从两行变成三行'), findsOneWidget);
    await tester.tap(find.text('保持换行位置'));
    await tester.pumpAndSettle();
    expect(state.preset.layout.layoutMode, LyricLayoutMode.fixed);
    expect(find.textContaining('统一按当前句样式计算换行'), findsOneWidget);
    final api = find.byTooltip('LyricPreset.layout.layoutMode');
    await tester.tap(api);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('LyricPreset.layout.layoutMode'), findsOneWidget);
  });

  testWidgets('Vinyl keeps angled fades after flattening and tilting again', (
    tester,
  ) async {
    final state = await mount(tester, const Size(400, 1000));
    state.select(demoPresets.singleWhere((p) => p.isVinyl));
    await tester.pumpAndSettle();
    await tester.tap(find.text('动效'));
    await tester.pumpAndSettle();
    final reset = find.byKey(const ValueKey('reset-edge-transform'));
    await tester.scrollUntilVisible(reset, 200);
    await tester.tap(reset);
    await tester.pumpAndSettle();
    expect(state.preset.effects.edgeTransform.isIdentity, isTrue);
    final tilt = find.byKey(const ValueKey('slider-rotateZ'));
    tester.widget<Slider>(tilt).onChanged!(-12);
    final code = exportPreset(state.selected, state.preset);
    expect(code, contains('rotateZ: -12.0'));
    expect(code, contains('rotateFade: true'));
  });

  testWidgets('countdown has three controls and supports history and export', (
    tester,
  ) async {
    final state = await mount(tester, const Size(400, 1000));
    expect(state.preset.countdown.enabled, isTrue);
    await tester.tap(find.byKey(const ValueKey('inspector-tab-2')));
    await tester.pumpAndSettle();
    for (final entry in {
      'dotCount': 5.0,
      'dotDuration': 4.0,
      'breathDuration': 1.5,
    }.entries) {
      final slider = find.byKey(ValueKey('slider-${entry.key}'));
      await tester.scrollUntilVisible(slider, 300);
      tester.widget<Slider>(slider).onChanged!(entry.value);
      await tester.pumpAndSettle();
    }
    expect(state.preset.countdown.dotCount, 5);
    expect(state.preset.countdown.dotDuration, const Duration(seconds: 4));
    expect(
      state.preset.countdown.breathDuration,
      const Duration(milliseconds: 1500),
    );
    state.undo();
    await tester.pumpAndSettle();
    expect(
      state.preset.countdown.breathDuration,
      state.selected.preset.countdown.breathDuration,
    );
    state.redo();
    await tester.pumpAndSettle();
    final code = exportPreset(state.selected, state.preset, chinese: true);
    expect(code, contains('dotCount: 5'));
    expect(code, contains('dotDuration: Duration(milliseconds: 4000)'));
    expect(code, contains('breathDuration: Duration(milliseconds: 1500)'));
    for (final label in ['圆点计时模式', '最短空白时长', '仅最后几秒显示', '圆点直径', '圆点消退方向']) {
      expect(find.text(label), findsNothing);
    }
    await tester.scrollUntilVisible(find.text('显示圆点倒计时'), -200);
    await tester.tap(find.byKey(const ValueKey('toggle-countdownEnabled')));
    await tester.pumpAndSettle();
    expect(state.preset.countdown.enabled, isFalse);
    expect(find.text('小圆点数量'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('single-line dots can be enabled independently of list mode', (
    tester,
  ) async {
    final state = await mount(tester, const Size(400, 1000));
    state.select(demoPresets.singleWhere((item) => item.isMist));
    await tester.tap(find.byKey(const ValueKey('inspector-tab-2')));
    await tester.pumpAndSettle();
    final toggle = find.byKey(const ValueKey('toggle-showDotsInActiveLine'));
    await tester.scrollUntilVisible(toggle, 300);
    expect(tester.widget<Switch>(toggle).value, isFalse);
    expect(find.byKey(const ValueKey('slider-dotCount')), findsNothing);
    expect(
      state.preset.countdown.breathDuration,
      const Duration(milliseconds: 1600),
    );

    state.setDisplayMode(LyricDisplayMode.scrollable);
    await tester.pumpAndSettle();
    final master = find.byKey(const ValueKey('toggle-countdownEnabled'));
    await tester.scrollUntilVisible(master, 300);
    expect(tester.widget<Switch>(master).value, isTrue);
    await tester.tap(master);
    await tester.pumpAndSettle();
    state.setDisplayMode(LyricDisplayMode.activeLine);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(toggle, 300);
    expect(state.preset.countdown.enabled, isFalse);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(state.preset.showsCountdownDots, isTrue);
    expect(find.byKey(const ValueKey('slider-dotCount')), findsOneWidget);
    expect(
      exportPreset(state.selected, state.preset),
      contains('showDotsInActiveLine: true'),
    );
    state.undo();
    expect(state.preset.countdown.enabled, isFalse);
    state.redo();
    state.setDisplayMode(LyricDisplayMode.scrollable);
    state.setDisplayMode(LyricDisplayMode.activeLine);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(toggle).value, isTrue);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(state.preset.countdown.enabled, isTrue);
    expect(state.preset.showsCountdownDots, isFalse);
  });

  testWidgets('inherited active opacity matches the preview', (tester) async {
    final state = await mount(tester, const Size(400, 1000));
    state.select(demoPresets.singleWhere((v) => v.id == 'apple-music'));
    await tester.pumpAndSettle();
    final slider = find.byKey(const ValueKey('slider-activeOpacity'));
    await tester.scrollUntilVisible(slider, 200);
    expect(
      tester.widget<Slider>(slider).value,
      LyricPresets.appleMusic.text.textStyle.color!.a,
    );
  });

  testWidgets('Spatial lines toggle independently of the camera and export', (
    tester,
  ) async {
    final state = await mount(tester, const Size(320, 568));
    final demo = demoPresets.singleWhere((v) => v.id == 'spatial');
    state.select(demo);
    await tester.pumpAndSettle();
    await tester.tap(find.text('动效'));
    await tester.pumpAndSettle();
    final lines = find.byKey(const ValueKey('toggle-spatialLines'));
    expect(
      find.byTooltip('LyricPreset.effects.camera.showLines'),
      findsOneWidget,
    );
    expect(find.text('切句动画'), findsNothing);
    expect(
      find.byKey(const ValueKey('slider-cylinderCurvature')),
      findsNothing,
    );
    expect(tester.widget<Switch>(lines).value, isTrue);
    expect(
      exportPreset(demo, state.preset),
      contains('camera: LyricCamera.spatial()'),
    );

    await tester.tap(lines);
    await tester.pumpAndSettle();
    expect(state.preset.hasCamera, isTrue);
    expect(state.preset.effects.camera.showLines, isFalse);
    expect(
      exportPreset(demo, state.preset),
      contains('camera: LyricCamera.spatial(showLines: false)'),
    );
    state.undo();
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(lines).value, isTrue);
    state.redo();
    state.update(
      state.preset.copyWith(displayMode: LyricDisplayMode.scrollable),
    );
    await tester.pumpAndSettle();
    expect(lines, findsNothing);
    expect(find.text('切句动画'), findsOneWidget);
    state.undo();
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(lines).value, isFalse);
  });

  testWidgets('Spatial line styling survives hiding and exports the draft', (
    tester,
  ) async {
    final state = await mount(tester, const Size(320, 568));
    final demo = demoPresets.singleWhere((v) => v.id == 'spatial');
    state.select(demo);
    await tester.pumpAndSettle();
    await tester.tap(find.text('动效'));
    await tester.pumpAndSettle();

    final inherit = find.byKey(const ValueKey('inherit-lineColor'));
    expect(tester.widget<ChoiceChip>(inherit).selected, isTrue);
    final ice = find.byTooltip('冰蓝').first;
    await tester.scrollUntilVisible(ice, 100);
    await tester.pumpAndSettle();
    await tester.tap(ice);
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(inherit).selected, isFalse);
    for (final (name, value) in [
      ('lineWidthFactor', 1.5),
      ('lineOpacity', .6),
    ]) {
      final slider = find.byKey(ValueKey('slider-$name'));
      await tester.scrollUntilVisible(slider, 100);
      tester.widget<Slider>(slider).onChanged!(value);
      await tester.pumpAndSettle();
    }
    final lights = find.byKey(const ValueKey('toggle-showLineLights'));
    await tester.scrollUntilVisible(lights, 100);
    await tester.pumpAndSettle();
    await tester.tap(lights);
    await tester.pumpAndSettle();
    const styled = LyricCamera.spatial(
      lineColor: Color(0xFF90E9EE),
      lineWidthFactor: 1.5,
      lineOpacity: .6,
      showLineLights: false,
    );
    expect(
      state.preset,
      demo.preset.copyWith(
        effects: demo.preset.effects.copyWith(camera: styled),
      ),
    );

    final lines = find.byKey(const ValueKey('toggle-spatialLines'));
    await tester.scrollUntilVisible(lines, -100);
    await tester.pumpAndSettle();
    await tester.tap(lines);
    await tester.pumpAndSettle();
    expect(inherit, findsNothing);
    final code = exportPreset(demo, state.preset);
    for (final field in [
      "import 'package:flutter/material.dart';",
      'showLines: false',
      'lineColor: Color(0xFF90E9EE)',
      'lineWidthFactor: 1.5',
      'lineOpacity: 0.6',
      'showLineLights: false',
    ]) {
      expect(code, contains(field));
    }
    await tester.tap(lines);
    await tester.pumpAndSettle();
    expect(state.preset.effects.camera, styled);
    await tester.ensureVisible(inherit);
    await tester.pumpAndSettle();
    await tester.tap(inherit);
    await tester.pumpAndSettle();
    expect(state.preset.effects.camera.lineColor, isNull);
    expect(exportPreset(demo, state.preset), isNot(contains('lineColor:')));
    state.undo();
    expect(state.preset.effects.camera, styled);
    expect(tester.takeException(), isNull);
  });

  testWidgets('3D sliders combine in whole steps on a narrow phone', (
    tester,
  ) async {
    final state = await mount(
      tester,
      const Size(320, 568),
      locale: const Locale('en'),
    );
    await tester.tap(find.text('Motion'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('3D transform'), 150);
    expect(state.preset.effects.edgeTransform.isIdentity, isTrue);
    final reset = find.byKey(const ValueKey('reset-edge-transform'));
    expect(tester.widget<TextButton>(reset).onPressed, isNull);

    for (final (key, field, min, max, divisions, value) in [
      ('cylinderCurvature', 'cylinderCurvature', 0, 2, 200, 1.269),
      ('rotateX', 'rotateX', -75, 75, 150, -42.2),
      ('rotateY', 'rotateY', -60, 60, 120, -22.8),
      ('rotateZ', 'rotateZ', -30, 30, 60, 24.1),
      ('offsetX', 'offsetX', -80, 80, 160, -31.8),
      ('edgeScale', 'scale', .5, 1, 50, .809),
    ]) {
      final finder = find.byKey(ValueKey('slider-$key'));
      await tester.scrollUntilVisible(finder, 130);
      final slider = tester.widget<Slider>(finder);
      expect((slider.min, slider.max, slider.divisions), (min, max, divisions));
      expect(
        find.byTooltip('LyricPreset.effects.edgeTransform.$field'),
        findsOneWidget,
      );
      slider.onChanged!(value);
      await tester.pumpAndSettle();
    }
    expect(
      state.preset.effects.edgeTransform,
      const LyricEdgeTransform(
        cylinderCurvature: 1.27,
        rotateX: -42,
        rotateY: -23,
        rotateZ: 24,
        offsetX: -32,
        scale: .81,
      ),
    );
    final code = exportPreset(state.selected, state.preset);
    expect(code, contains('edgeTransform: const LyricEdgeTransform('));
    expect(code, contains('cylinderCurvature: 1.27'));
    expect(code, contains('rotateX: -42.0'));
    expect(code, contains('rotateY: -23.0'));
    expect(code, contains('rotateZ: 24.0'));
    expect(code, contains('offsetX: -32.0'));
    expect(code, contains('scale: 0.81'));
    final scale = find.byKey(const ValueKey('reset-edgeScale'));
    await tester.scrollUntilVisible(scale, -80);
    await tester.pumpAndSettle();
    final beforeReset = state.preset.effects.edgeTransform;
    await tester.tap(scale);
    await tester.pumpAndSettle();
    expect(state.preset.effects.edgeTransform, beforeReset.copyWith(scale: 1));
    final yaw = find.byKey(const ValueKey('reset-rotateY'));
    await tester.scrollUntilVisible(yaw, -100);
    await tester.pumpAndSettle();
    final tilted = state.preset.effects.edgeTransform;
    await tester.tap(yaw);
    await tester.pumpAndSettle();
    expect(state.preset.effects.edgeTransform, tilted.copyWith(rotateY: 0));
    expect(
      exportPreset(state.selected, state.preset),
      isNot(contains('rotateY:')),
    );
    state.undo();
    await tester.pumpAndSettle();
    expect(state.preset.effects.edgeTransform, tilted);
    final curvature = find.byKey(const ValueKey('reset-cylinderCurvature'));
    await tester.scrollUntilVisible(curvature, -100);
    await tester.pumpAndSettle();
    await tester.tap(curvature);
    await tester.pumpAndSettle();
    expect(
      state.preset.effects.edgeTransform,
      tilted.copyWith(cylinderCurvature: 0),
    );
    expect(
      exportPreset(state.selected, state.preset),
      isNot(contains('cylinderCurvature:')),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Reel exposes curvature and transition timing in single-line mode',
    (tester) async {
      final state = await mount(tester, const Size(320, 568));
      state.select(demoPresets.singleWhere((v) => v.id == 'reel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('动效'));
      await tester.pumpAndSettle();
      final roll = find.byKey(const ValueKey('slider-cylinderCurvature'));
      expect(roll.hitTestable(), findsOneWidget);
      expect(find.text('滚筒切句'), findsOneWidget);
      expect(find.text('3D 变换'), findsNothing);
      final slider = tester.widget<Slider>(roll);
      expect(slider.value, 1);
      slider.onChangeStart!(slider.value);
      slider.onChanged!(.57);
      slider.onChanged!(.826);
      slider.onChangeEnd!(.826);
      await tester.pumpAndSettle();
      expect(find.text('83%'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('reset-cylinderCurvature')));
      await tester.pumpAndSettle();
      expect(tester.widget<Slider>(roll).value, 0);
      await tester.tap(find.byTooltip('撤销修改'));
      await tester.pumpAndSettle();
      expect(tester.widget<Slider>(roll).value, .83);
      for (final (name, value) in [
        ('enterDuration', 480.0),
        ('exitDuration', 410.0),
      ]) {
        final timing = find.byKey(ValueKey('slider-$name'));
        await tester.scrollUntilVisible(timing, 150);
        tester.widget<Slider>(timing).onChanged!(value);
        await tester.pumpAndSettle();
      }
      final code = exportPreset(state.selected, state.preset);
      expect(code, contains('displayMode: LyricDisplayMode.activeLine'));
      expect(code, contains('cylinderCurvature: 0.83'));
      expect(code, contains('enterDuration: Duration(milliseconds: 480)'));
      expect(code, contains('exitDuration: Duration(milliseconds: 410)'));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'single-line roll preserves settings across transitions and lists',
    (tester) async {
      final state = await mount(tester, const Size(400, 1000));
      state.select(demoPresets.singleWhere((v) => v.id == 'reel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('动效'));
      await tester.pumpAndSettle();
      final roll = find.byKey(const ValueKey('slider-cylinderCurvature'));
      tester.widget<Slider>(roll).onChanged!(1.21);
      await tester.pumpAndSettle();
      for (final name in ['mist', 'none']) {
        await tester.tap(find.byKey(ValueKey('choice-lineTransition-$name')));
        await tester.pumpAndSettle();
        expect(roll, findsNothing);
        expect(state.preset.effects.edgeTransform.cylinderCurvature, 1.21);
        await tester.tap(
          find.byKey(const ValueKey('choice-lineTransition-classic')),
        );
        await tester.pumpAndSettle();
        expect(tester.widget<Slider>(roll).value, 1.21);
      }
      await tester.tap(find.text('布局'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('多行列表'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('动效'));
      await tester.pumpAndSettle();
      expect(find.text('3D 变换'), findsOneWidget);
      expect(tester.widget<Slider>(roll).value, 1.21);
      expect(find.byKey(const ValueKey('slider-rotateX')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a single 3D gesture survives preset and display mode changes', (
    tester,
  ) async {
    final state = await mount(tester, const Size(400, 1000));
    final selected = state.selected;
    await tester.tap(find.text('动效'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('3D 变换'), 200);
    final finder = find.byKey(const ValueKey('slider-rotateX'));
    final slider = tester.widget<Slider>(finder);
    slider.onChangeStart!(slider.value);
    slider.onChanged!(-12);
    slider.onChanged!(38);
    slider.onChangeEnd!(38);
    await tester.pumpAndSettle();
    expect(find.text('38°'), findsOneWidget);
    expect(
      exportPreset(selected, state.preset),
      contains('edgeTransform: const LyricEdgeTransform(rotateX: 38.0)'),
    );
    state.undo();
    expect(state.preset, selected.preset);
    state.redo();
    state.select(demoPresets.singleWhere((v) => v.id == 'curved-3d'));
    await tester.pumpAndSettle();
    // The previous preset was scrolled down to its transform controls.
    // This preset starts with them at the top of the Motion tab.
    expect(finder.hitTestable(), findsOneWidget);
    expect(tester.widget<Slider>(finder).value, 0);
    state.select(selected);
    state.update(
      state.preset.copyWith(displayMode: LyricDisplayMode.activeLine),
    );
    await tester.pumpAndSettle();
    expect(finder, findsNothing);
    expect(find.text('3D 变换'), findsNothing);
    final roll = find.byKey(const ValueKey('slider-cylinderCurvature'));
    expect(roll.hitTestable(), findsOneWidget);
    tester.widget<Slider>(roll).onChanged!(.75);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reset-cylinderCurvature')));
    await tester.pumpAndSettle();
    expect(state.preset.effects.edgeTransform.rotateX, 38);
    expect(state.preset.effects.edgeTransform.cylinderCurvature, 0);
    state.update(
      state.preset.copyWith(displayMode: LyricDisplayMode.scrollable),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(finder).value, 38);
  });

  testWidgets('flattening a 3D preset is a local, undoable change', (
    tester,
  ) async {
    final state = await mount(tester, const Size(400, 1000));
    state.select(demoPresets.singleWhere((v) => v.id == 'curved-3d'));
    await tester.pumpAndSettle();
    expect(
      exportPreset(state.selected, state.preset),
      contains(
        'edgeTransform: LyricEdgeTransform('
        'rotateZ: 13.0, offsetX: -28.0, scale: 0.68)',
      ),
    );
    await tester.tap(find.text('动效'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('3D 变换'), 200);
    for (final label in [
      '滚筒曲率',
      '上下翻转 X',
      '左右倾斜 Y',
      '平面旋转 Z',
      '横向偏移',
      '远端缩放',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('13°'), findsOneWidget);
    expect(find.text('-28 px'), findsOneWidget);
    expect(find.text('68%'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('slider-rotateZ')));
    await tester.pumpAndSettle();
    expect(
      state.preset.effects.edgeTransform,
      const LyricEdgeTransform(offsetX: -28, scale: .68),
    );
    expect(
      exportPreset(state.selected, state.preset),
      contains('LyricEdgeTransform(offsetX: -28.0, scale: 0.68)'),
    );
    await tester.tap(find.text('-28 px'));
    await tester.pumpAndSettle();
    expect(
      state.preset.effects.edgeTransform,
      const LyricEdgeTransform(scale: .68),
    );
    state.update(
      state.preset.copyWith(
        layout: state.preset.layout.copyWith(lineSpacing: 42),
      ),
    );
    await tester.pumpAndSettle();
    final beforeReset = state.preset;
    await tester.tap(find.byKey(const ValueKey('reset-edge-transform')));
    await tester.pumpAndSettle();
    expect(state.preset.layout.lineSpacing, 42);
    expect(state.preset.effects.edgeTransform.isIdentity, isTrue);
    expect(find.text('100%'), findsOneWidget);
    final flattened = exportPreset(state.selected, state.preset);
    expect(flattened, isNot(contains('edgeTransform:')));
    expect(flattened, contains('lineSpacing: 42.0'));
    state.undo();
    await tester.pumpAndSettle();
    expect(state.preset, beforeReset);
    expect(find.text('68%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('float mode can be edited, retained, undone and exported', (
    tester,
  ) async {
    final state = await mount(tester, const Size(400, 1000));
    state.select(demoPresets.singleWhere((v) => v.id == 'apple-music'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('inspector-tab-2')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('仅高亮文字'), 300);
    await tester.tap(find.text('仅高亮文字'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('当前句全部文字').last);
    await tester.pumpAndSettle();
    expect(state.preset.motion.wordEffects.floatMode, LyricFloatMode.all);
    final amplitude = find.byKey(const ValueKey('slider-floatAmplitude'));
    await tester.scrollUntilVisible(amplitude, -200);
    tester.widget<Slider>(amplitude).onChanged!(2.5);
    await tester.pumpAndSettle();
    expect(state.preset.motion.wordEffects.floatMode, LyricFloatMode.all);
    expect(
      exportPreset(state.selected, state.preset, chinese: true),
      contains('floatMode: LyricFloatMode.all'),
    );
    state.undo();
    state.undo();
    await tester.pumpAndSettle();
    expect(
      state.preset.motion.wordEffects.floatMode,
      LyricFloatMode.highlighted,
    );
    state.redo();
    await tester.pumpAndSettle();
    expect(state.preset.motion.wordEffects.floatMode, LyricFloatMode.all);
    expect(tester.takeException(), isNull);
  });

  testWidgets('clipboard failure offers selectable code instead of success', (
    tester,
  ) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          throw PlatformException(code: 'clipboard_unavailable');
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await mount(tester, const Size(400, 1000));
    await tester.tap(find.byKey(const ValueKey('copy-preset')));
    await tester.pumpAndSettle();
    expect(find.textContaining('剪贴板不可用'), findsOneWidget);
    expect(find.textContaining('已复制 Dart 配置'), findsNothing);
    await tester.tap(find.text('查看代码'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('preset-code')), findsOneWidget);
  });
}
