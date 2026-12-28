// @dart=3.8

import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric/src/view/lyric_viewport.dart';
import 'package:flutter_lyric_example/demo_presets.dart';
import 'package:flutter_lyric_example/edit_preset.dart';
import 'package:flutter_lyric_example/playback_controls.dart';
import 'package:flutter_lyric_example/preset_export.dart';
import 'package:flutter_lyric_example/preset_gallery.dart';
import 'package:flutter_lyric_example/studio.dart';
import 'package:flutter_lyric_example/scroll_tuning.dart';
import 'package:flutter_lyric_example/studio_localizations.dart';
import 'package:flutter_lyric_example/studio_state.dart';
import 'package:flutter_lyric_example/studio_theme.dart';
import 'package:flutter_test/flutter_test.dart';

// Character Float intentionally keeps repainting, even with paused playback.
Future<void> pumpStudio(WidgetTester tester) async {
  await tester.pump();
  for (var frame = 0; frame < 75; frame++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  test('gallery distinguishes built-in presets from Studio styles', () {
    final state = StudioState();
    addTearDown(state.dispose);
    expect(state.selected.id, 'apple-music');
    expect(state.preset, same(LyricPresets.appleMusic));
    expect(
      {
        for (final item in state.catalog)
          if (item.libraryName != null) item.libraryName!: item.preset,
      },
      const {
        'appleMusic': LyricPresets.appleMusic,
        'moss': LyricPresets.moss,
        'aurora': LyricPresets.aurora,
        'cascade': LyricPresets.cascade,
        'pulse': LyricPresets.pulse,
        'cinema': LyricPresets.cinema,
        'drift': LyricPresets.drift,
      },
    );
    expect(state.catalog, hasLength(11));
    expect(state.catalog.first.id, 'apple-music');
  });

  test('gallery filters preserve catalog order', () {
    final state = StudioState();
    addTearDown(state.dispose);
    expect(state.filter, PresetFilter.all);
    expect(state.filteredCatalog, state.catalog);

    List<String> ids(PresetFilter filter) {
      state.setFilter(filter);
      return state.filteredCatalog.map((item) => item.id).toList();
    }

    final singleLine = ids(PresetFilter.singleLine);
    expect(singleLine, ['cinema']);
    expect(
      ids(PresetFilter.scrolling),
      state.catalog
          .map((item) => item.id)
          .where((id) => !singleLine.contains(id)),
    );
  });

  test(
    'gallery filters use original settings and preserve the selected draft',
    () {
      final state = StudioState();
      addTearDown(state.dispose);
      final cinema = state.catalog.singleWhere((item) => item.id == 'cinema');
      state.select(cinema);
      final draft = cinema.preset.copyWith(
        displayMode: LyricDisplayMode.scrollable,
      );
      state.update(draft);

      state.setFilter(PresetFilter.scrolling);
      expect(state.filteredCatalog, isNot(contains(cinema)));
      expect(state.selected, cinema);
      expect(state.preset, draft);
      state.setFilter(PresetFilter.singleLine);
      expect(state.filteredCatalog, contains(cinema));
      expect(state.selected, cinema);
      expect(state.preset, draft);
      state.undo();
      expect(state.preset, cinema.preset);
    },
  );

  test(
    'drafts, grouped slider undo, redo and reset stay local to each preset',
    () {
      final state = StudioState();
      addTearDown(state.dispose);
      final first = state.selected;
      final original = state.preset;
      state.beginGesture();
      state.update(state.preset.copyWith(lineSpacing: 40));
      state.update(state.preset.copyWith(lineSpacing: 50));
      state.endGesture();
      state.select(demoPresets[1]);
      expect(state.preset, demoPresets[1].preset);
      expect(state.canUndo, false);
      state.update(state.preset.copyWith(lineSpacing: 60));
      state.select(first);
      expect(state.preset.lineSpacing, 50);
      state.undo();
      expect(state.preset, original);
      expect(state.canUndo, false);
      state.redo();
      expect(state.preset.lineSpacing, 50);
      state.reset();
      expect(state.preset, original);
      state.undo();
      expect(state.preset.lineSpacing, 50);
      state.select(demoPresets[1]);
      expect(state.preset.lineSpacing, 60);
    },
  );

  test(
    'scroll tuning preserves distance-based durations and custom curves',
    () {
      final source = LyricScrollAnimation.custom(
        (distance) => LyricAnimation(
          duration: Duration(milliseconds: 1200 + distance.round()),
          curve: Curves.elasticOut,
        ),
      );
      final tuned = tuneScroll(source, milliseconds: 900);
      expect(tuned.resolver, isNotNull);
      expect(tuned.resolve(100).duration.inMilliseconds, 900);
      expect(
        tuned.resolve(500).duration,
        greaterThan(tuned.resolve(100).duration),
      );
      expect(tuned.resolve(100).curve, Curves.elasticOut);
      final curve = tuneScroll(source, curve: Curves.linear);
      expect(curve.resolve(500).duration, source.resolve(500).duration);
      expect(curve.resolve(500).curve, Curves.linear);
      final disabled = tuneScroll(curve, milliseconds: 0);
      final restored = tuneScroll(disabled, milliseconds: 900);
      expect(
        restored.resolve(500).duration,
        greaterThan(restored.resolve(100).duration),
      );
      expect(restored.resolve(500).curve, Curves.linear);
    },
  );

  Future<(StudioState, LyricController)> mount(
    WidgetTester tester,
    Size size, {
    double textScale = 1,
    Locale locale = const Locale('zh'),
    String? playbackError,
    VoidCallback? onRetry,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = LyricController()
      ..load(
        '[00:00.00]Morning light\n[00:03.00]A train is pulling into the station\n[00:06.00]We are heading home',
        translation: '[00:00.00]晨光\n[00:03.00]列车正在进站',
      );
    final state = StudioState();
    addTearDown(controller.dispose);
    addTearDown(state.dispose);
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        supportedLocales: studioLocales,
        localizationsDelegates: studioDelegates,
        theme: studioTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: LyricStudio(
          controller: controller,
          state: state,
          onLineTap: (details) => controller.setPosition(details.seekPosition),
          onLanguageChanged: playbackError == null ? null : (_) {},
          playback: PlaybackControls(
            position: Duration.zero,
            duration: const Duration(minutes: 3),
            playing: false,
            error: playbackError,
            onRetry: onRetry,
            onPlay: () {},
            onSeek: controller.setPosition,
          ),
        ),
      ),
    );
    await pumpStudio(tester);
    return (state, controller);
  }

  testWidgets('phone and desktop share the filter without switching playback', (
    tester,
  ) async {
    final (state, controller) = await mount(tester, const Size(320, 568));
    const position = Duration(seconds: 4);
    controller.setPosition(position);
    final cinema = find.byKey(const ValueKey('preset-cinema'));
    final apple = find.byKey(const ValueKey('preset-apple-music'));
    await tester.tap(find.text('单句'));
    await pumpStudio(tester);
    expect(apple, findsNothing);
    expect(state.selected.id, 'apple-music');
    await tester.tap(cinema);
    await tester.pumpAndSettle();
    expect(state.selected.id, 'cinema');

    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpAndSettle();
    expect(find.text('预设 · 1'), findsOneWidget);
    expect(cinema, findsOneWidget);
    await tester.tap(find.text('滚动'));
    await tester.pumpAndSettle();
    expect(cinema, findsNothing);
    expect(state.selected.id, 'cinema');
    await tester.tap(find.text('全部'));
    await tester.pumpAndSettle();
    expect(apple, findsOneWidget);
    expect(controller.position, position);
    expect(controller.attachedViewIds, hasLength(1));
  });

  void expectVisibleRows(WidgetTester tester) {
    final session = tester
        .renderObject<RenderLyricViewport>(find.byType(LyricViewport))
        .session;
    final painter = session.painter!;
    final recorder = ui.PictureRecorder();
    painter.paint(Canvas(recorder), session.size);
    recorder.endRecording().dispose();
    expect(painter.debugPaintedLines, greaterThan(1));
  }

  testWidgets(
    'Studio mode changes keep Cinema neighbors visible and export Focus',
    (tester) async {
      final (state, _) = await mount(tester, const Size(1440, 1000));
      state.select(state.catalog.singleWhere((item) => item.id == 'cinema'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('inspector-tab-1')));
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey('choice-displayMode-scrollable')),
      );
      await pumpStudio(tester);
      expectVisibleRows(tester);
      expect(state.preset.displayMode, LyricDisplayMode.scrollable);
      expect(state.preset.lineTransition, LyricLineTransitions.focus);
      final code = exportPreset(state.selected, state.preset);
      expect(code, contains('displayMode: LyricDisplayMode.scrollable'));
      expect(code, contains('lineTransition: LyricLineTransitions.focus,'));
      state.undo();
      expect(state.preset, LyricPresets.cinema);
      state.redo();
      expect(state.preset.lineTransition, LyricLineTransitions.focus);
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey('choice-displayMode-activeLine')),
      );
      await pumpStudio(tester);
      expect(state.preset, LyricPresets.cinema);
      expect(state.isModified(state.selected), isFalse);
    },
  );

  test(
    'timing edits matching the other mode survive undo, redo and export',
    () {
      final state = StudioState();
      addTearDown(state.dispose);
      state.select(state.catalog.singleWhere((item) => item.id == 'cinema'));
      const focus = LyricLineTransitions.focus;
      const cinema = LyricLineTransitions.cinematic;
      final edited = cinema.copyWith(
        enterDuration: focus.enterDuration,
        exitDuration: focus.exitDuration,
      );
      state.update(state.preset.copyWith(lineTransition: edited));
      state.setDisplayMode(LyricDisplayMode.scrollable);
      expect(state.preset.lineTransition, focus);
      state.undo();
      state.redo();
      state.setDisplayMode(LyricDisplayMode.activeLine);
      expect(state.preset.lineTransition, edited);
      final code = exportPreset(state.selected, state.preset);
      expect(code, contains('enterDuration: Duration(milliseconds: 800)'));
      expect(code, contains('exitDuration: Duration(milliseconds: 650)'));

      state.reset();
      state.setDisplayMode(LyricDisplayMode.scrollable);
      state.update(
        state.preset.copyWith(
          lineTransition: focus.copyWith(enterDuration: cinema.enterDuration),
        ),
      );
      state.setDisplayMode(LyricDisplayMode.activeLine);
      expect(state.preset.lineTransition, cinema);
      expect(state.isModified(state.selected), isTrue);
      state.reset();
      expect(state.isModified(state.selected), isFalse);
      state.undo();
      state.setDisplayMode(LyricDisplayMode.scrollable);
      expect(
        state.preset.lineTransition,
        focus.copyWith(enterDuration: cinema.enterDuration),
      );
    },
  );

  testWidgets(
    'Studio mode changes preserve timing edits and explicit effects',
    (tester) async {
      final (state, _) = await mount(tester, const Size(1440, 1000));
      await tester.tap(find.byKey(const ValueKey('inspector-tab-1')));
      await tester.pump();
      final timed = LyricLineTransitions.focus.copyWith(
        enterDuration: const Duration(milliseconds: 321),
        exitCurve: Curves.bounceOut,
      );
      for (final transition in [
        timed,
        LyricLineTransitions.slideFade,
        LyricLineTransitions.none,
        const LyricLineTransition.effects([LyricLineEffect.fade(.27)]),
      ]) {
        final before = state.preset.copyWith(lineTransition: transition);
        state.update(before);
        await tester.pump();
        await tester.tap(
          find.byKey(const ValueKey('choice-displayMode-activeLine')),
        );
        await tester.pump();
        expect(state.preset.displayMode, LyricDisplayMode.activeLine);
        if (transition == timed) {
          expect(
            state.preset.lineTransition,
            LyricLineTransitions.cinematic.copyWith(
              enterDuration: timed.enterDuration,
              exitCurve: timed.exitCurve,
            ),
          );
          final code = exportPreset(state.selected, state.preset);
          expect(code, contains('LyricLineTransitions.cinematic.copyWith('));
          expect(code, contains('enterDuration: Duration(milliseconds: 321)'));
          expect(code, contains('exitCurve: Curves.bounceOut'));
        } else {
          expect(state.preset.lineTransition, same(transition));
        }
        await tester.tap(
          find.byKey(const ValueKey('choice-displayMode-scrollable')),
        );
        await tester.pump();
        expect(state.preset, before);
      }
    },
  );

  for (final name in [
    'fade',
    'slideFade',
    'spring',
    'orbit',
    'step',
    'focus',
  ]) {
    testWidgets('$name keeps neighboring and browsed lyrics visible', (
      tester,
    ) async {
      final (_, controller) = await mount(tester, const Size(1440, 1000));
      controller.loadDocument(
        LyricDocument(
          lines: List.generate(
            20,
            (i) => LyricLine(
              start: Duration(seconds: i),
              text: 'Line $i',
            ),
          ),
        ),
      );
      await pumpStudio(tester);
      await tester.tap(find.byKey(const ValueKey('inspector-tab-2')));
      await pumpStudio(tester);
      final choice = find.byKey(ValueKey('choice-lineTransition-$name'));
      await tester.scrollUntilVisible(
        choice,
        120,
        scrollable: find
            .descendant(
              of: find.byType(EditPreset),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(choice);
      await pumpStudio(tester);
      final session = tester
          .renderObject<RenderLyricViewport>(find.byType(LyricViewport))
          .session;
      expectVisibleRows(tester);
      controller.setPosition(const Duration(seconds: 1));
      await pumpStudio(tester);
      expectVisibleRows(tester);
      await controller.scrollToLine(12, animate: false);
      await pumpStudio(tester);
      expect(session.selectedIndex, 12);
      expect(session.visibleIndices, isNot(contains(session.activeIndex)));
      expectVisibleRows(tester);
      await tester.tapAt(
        tester.getTopLeft(find.byType(LyricView)) + session.lineRect(12).center,
      );
      await pumpStudio(tester);
      expect(controller.activeLineIndex, 12);
    });
  }

  for (final size in [
    const Size(320, 568),
    const Size(768, 1024),
    const Size(1440, 1000),
  ]) {
    testWidgets('Studio independently tunes Apple transitions at $size', (
      tester,
    ) async {
      final (state, controller) = await mount(tester, size);
      state.select(demoPresets.singleWhere((item) => item.id == 'apple-music'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      if (find.byType(EditPreset).evaluate().isEmpty) {
        await tester.tap(find.text('调节'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.tap(find.byKey(const ValueKey('inspector-tab-2')));
      await tester.pump();
      final combination = find.byKey(
        const ValueKey('choice-lineTransition-slideFade'),
      );
      final inspectorScroll = find
          .descendant(
            of: find.byType(EditPreset),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        combination,
        120,
        scrollable: inspectorScroll,
      );
      await tester.pump();
      await tester.tap(combination);
      await tester.pump();
      expect(state.preset.lineTransition.effects, const [
        LyricLineEffect.slide(Offset(24, 8)),
        LyricLineEffect.fade(.5),
      ]);
      expect(state.preset.lineMotion, LyricPresets.appleMusic.lineMotion);
      expect(state.preset.wordEffects, LyricPresets.appleMusic.wordEffects);
      final slider = find.byKey(const ValueKey('slider-enterDuration'));
      await tester.scrollUntilVisible(
        slider,
        200,
        scrollable: inspectorScroll,
        maxScrolls: 60,
      );
      await tester.pump();
      await tester.drag(slider, const Offset(25, 0));
      await tester.pump();
      expect(state.preset.lineTransition.effects.length, 2);
      expect(
        state.preset.lineTransition.enterDuration,
        isNot(const Duration(milliseconds: 250)),
      );
      controller.setPosition(const Duration(seconds: 3));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      state.undo();
      await tester.pump();
      expect(
        state.preset.lineTransition.enterDuration,
        const Duration(milliseconds: 250),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final control in ['waveAmplitude', 'maxLag']) {
    testWidgets('dragging $control to zero is one undoable edit', (
      tester,
    ) async {
      final (state, _) = await mount(
        tester,
        const Size(1460, 960),
        locale: const Locale('en'),
      );
      await tester.tap(find.byKey(const ValueKey('inspector-tab-2')));
      await tester.pump();
      if (control == 'maxLag') {
        state.update(
          state.preset.copyWith(lineMotion: const LyricLineMotion(maxLag: 64)),
        );
        await tester.pump();
      }
      final original = state.preset;
      final slider = find.byKey(ValueKey('slider-$control'));
      await tester.scrollUntilVisible(
        slider,
        360,
        scrollable: find
            .descendant(
              of: find.byType(EditPreset),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pump();
      final gesture = await tester.startGesture(tester.getCenter(slider));
      await gesture.moveBy(const Offset(-300, 0));
      // Rebuild at zero before releasing the pointer.
      await tester.pump();
      await gesture.up();
      await tester.pump();
      final changed = state.preset;
      expect(
        control == 'maxLag'
            ? changed.lineMotion.maxLag
            : changed.lineMotion.waveAmplitude,
        0,
      );
      expect(slider, findsNothing);
      expect(state.canUndo, isTrue);
      state.update(changed.copyWith(lineSpacing: changed.lineSpacing + 1));
      await tester.pump();
      await tester.tap(find.byTooltip('Undo'));
      await tester.pump();
      expect(state.preset, changed);
      await tester.tap(find.byTooltip('Undo'));
      await tester.pump();
      expect(state.preset, original);
      await tester.tap(find.byTooltip('Redo'));
      await tester.pump();
      expect(state.preset, changed);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('desktop edits live, preserves drafts and compares original', (
    tester,
  ) async {
    final (state, controller) = await mount(tester, const Size(1600, 1000));
    expect(find.byType(EditPreset), findsOneWidget);
    final slider = find.byKey(const ValueKey('slider-activeFontSize'));
    await tester.drag(slider, const Offset(35, 0));
    await pumpStudio(tester);
    final modified = state.preset;
    expect(modified, isNot(state.selected.preset));
    for (final (id, dy) in [('aurora', -240.0), ('apple-music', 240.0)]) {
      final card = find.byKey(ValueKey('preset-$id'));
      await tester.dragUntilVisible(
        card,
        find.byType(PresetGallery),
        Offset(0, dy),
      );
      await tester.pump();
      await tester.tap(card);
      await pumpStudio(tester);
      expect(state.selected.id, id);
    }
    expect(state.preset, modified);
    await tester.tap(find.byTooltip('原版对照'));
    await pumpStudio(tester);
    expect(find.byType(LyricView), findsNWidgets(2));
    final views = tester.widgetList<LyricView>(find.byType(LyricView)).toList();
    expect(views[0].preset!.activeTextStyle, modified.activeTextStyle);
    expect(
      views[1].preset!.activeTextStyle,
      state.selected.preset.activeTextStyle,
    );
    expect(views.every((v) => identical(v.controller, controller)), true);
    await tester.tap(find.byTooltip('撤销修改'));
    await pumpStudio(tester);
    expect(state.preset, state.selected.preset);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'phone can view and retry a failed copy after closing the editor',
    (tester) async {
      final (state, _) = await mount(tester, const Size(390, 844));
      final code = exportPreset(state.selected, state.preset, chinese: true);
      final messenger = tester.binding.defaultBinaryMessenger;
      var blocked = true;
      String? copied;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          if (blocked) throw PlatformException(code: 'clipboard_unavailable');
          copied = call.arguments['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.tap(find.text('调节'));
      await pumpStudio(tester);
      await tester.tap(find.byKey(const ValueKey('copy-preset')));
      await pumpStudio(tester);
      expect(find.text('查看代码'), findsOneWidget);
      await tester.tap(find.byTooltip('关闭调节面板'));
      await pumpStudio(tester);
      expect(find.byType(EditPreset), findsNothing);
      state.select(demoPresets[1]);
      await tester.pump();
      await tester.tap(find.text('查看代码'));
      await pumpStudio(tester);
      expect(tester.takeException(), isNull);
      final preview = find.byKey(const ValueKey('preset-code'));
      expect(tester.widget<SelectableText>(preview).data, code);
      blocked = false;
      await tester.tap(find.text('复制代码'));
      await pumpStudio(tester);
      expect(copied, code);
      expect(preview, findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('phone keeps the lyric session while resizing the editor', (
    tester,
  ) async {
    final (state, _) = await mount(tester, const Size(390, 844));
    RenderLyricViewport viewport() =>
        tester.renderObject<RenderLyricViewport>(find.byType(LyricViewport));
    final session = viewport().session;
    final initial = session.size;
    final layout = session.layout!;

    await tester.tap(find.text('调节'));
    await pumpStudio(tester);
    expect(viewport().session, same(session));
    expect(session.layout, same(layout));
    expect(session.size.width, initial.width);
    final list = find.descendant(
      of: find.byType(EditPreset),
      matching: find.byType(ListView),
    );
    final drag = await tester.startGesture(
      tester.getRect(list).centerLeft + const Offset(8, 0),
    );
    await drag.moveBy(const Offset(0, -30)); // Cross the drag threshold.
    await tester.pump();
    for (var step = 0; step < 3; step++) {
      final height = session.size.height;
      await drag.moveBy(const Offset(0, -30));
      await tester.pump(const Duration(milliseconds: 16));
      expect(viewport().session, same(session));
      expect(session.size.width, initial.width);
      expect(session.size.height, lessThan(height));
    }
    await drag.up();

    final spacing = state.preset.lineSpacing + 4;
    state.update(state.preset.copyWith(lineSpacing: spacing));
    await tester.pump();
    expect(session.preset.lineSpacing, spacing);
    final edited = session.layout!;
    expect(edited, isNot(same(layout)));
    await tester.tap(find.byTooltip('关闭调节面板'));
    await pumpStudio(tester);
    expect(viewport().session, same(session));
    expect(session.layout, same(edited));
    expect(session.size, initial);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'phone can adjust every category, close sheet and switch presets',
    (tester) async {
      final (state, _) = await mount(tester, const Size(390, 844));
      await tester.tap(find.text('调节'));
      await pumpStudio(tester);
      expect(find.byType(EditPreset), findsOneWidget);
      expect(
        tester.getRect(find.byType(LyricView)).bottom,
        lessThan(tester.getTopLeft(find.byType(EditPreset)).dy),
        reason: 'Keep the live lyrics visible above the mobile inspector.',
      );
      await Scrollable.ensureVisible(
        tester.element(find.byKey(const ValueKey('slider-fontSize'))),
        alignment: .3,
      );
      await tester.pump();
      await tester.drag(
        find.byKey(const ValueKey('slider-fontSize')),
        const Offset(24, 0),
      );
      await pumpStudio(tester);
      expect(state.isModified(state.selected), true);
      for (var i = 1; i < 4; i++) {
        await tester.tap(find.byKey(ValueKey('inspector-tab-$i')));
        await pumpStudio(tester);
        expect(tester.takeException(), isNull);
      }
      await tester.tap(find.byTooltip('关闭调节面板'));
      await pumpStudio(tester);
      final aurora = find.byKey(const ValueKey('preset-aurora'));
      await tester.dragUntilVisible(
        aurora,
        find.byType(PresetGallery),
        const Offset(-140, 0),
      );
      await pumpStudio(tester);
      await tester.tap(aurora);
      await pumpStudio(tester);
      expect(state.selected.id, 'aurora');
      expect(find.text('极光'), findsWidgets);
      await tester.tap(find.byTooltip('原版对照'));
      await pumpStudio(tester);
      expect(find.text('原始配置'), findsOneWidget);
      await tester.tap(find.text('返回'));
      await pumpStudio(tester);
      expect(find.text('实时预览'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final size in [
    const Size(320, 568),
    const Size(768, 1024),
    const Size(1024, 768),
    const Size(844, 390),
  ]) {
    testWidgets('responsive layout has no overflow at $size', (tester) async {
      await mount(tester, size);
      expect(tester.takeException(), isNull);
      expect(find.byType(LyricView), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets(
      'desktop gallery fits English labels and thumbnails at $scale×',
      (tester) async {
        await mount(
          tester,
          const Size(1280, 680),
          locale: const Locale('en'),
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Presets · 11'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('preset-apple-music')).hitTestable(),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  for (final scale in [1.5, 2.0]) {
    testWidgets('small phones fit preset captions at $scale×', (tester) async {
      final (state, _) = await mount(
        tester,
        const Size(320, 568),
        textScale: scale,
      );
      state.select(state.catalog.singleWhere((item) => item.id == 'cinema'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('playback-slider')).hitTestable(),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final (size, scale) in const [
    (Size(320, 568), 1.5),
    (Size(320, 568), 2.0),
    (Size(360, 700), 2.0),
  ]) {
    testWidgets(
      'playback retry fits preview and comparison at $size, $scale×',
      (tester) async {
        var retries = 0;
        await mount(
          tester,
          size,
          locale: const Locale('en'),
          textScale: scale,
          playbackError: 'Playback failed. Check your audio output.',
          onRetry: () => retries++,
        );
        for (final compare in [false, true]) {
          if (compare) {
            await tester.tap(find.byTooltip('Compare with original'));
            await pumpStudio(tester);
          }
          expect(tester.takeException(), isNull);
          expect(tester.getSize(find.byType(LyricView)).height, greaterThan(0));
          await tester.tap(find.text('Retry'));
          await tester.pump();
          expect(retries, compare ? 2 : 1);
        }
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('phone supports larger system text and audio failure retry', (
    tester,
  ) async {
    await mount(tester, const Size(390, 844), textScale: 1.3);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('调节'));
    await pumpStudio(tester);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    var retried = false;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        supportedLocales: studioLocales,
        localizationsDelegates: studioDelegates,
        home: Scaffold(
          body: PlaybackControls(
            position: const Duration(seconds: 10),
            duration: Duration.zero,
            playing: false,
            error: '音频加载失败，请重试',
            onPlay: () {},
            onSeek: (_) {},
            onRetry: () => retried = true,
          ),
        ),
      ),
    );
    await tester.tap(find.text('重试'));
    expect(retried, true);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
