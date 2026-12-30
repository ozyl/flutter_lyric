// @dart=3.8

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric/src/view/lyric_viewport.dart';
import 'package:flutter_lyric_example/demo_presets.dart';
import 'package:flutter_lyric_example/demo_songs.dart';
import 'package:flutter_lyric_example/main.dart';
import 'package:flutter_lyric_example/mist_backdrop.dart';
import 'package:flutter_lyric_example/playback_controls.dart';
import 'package:flutter_lyric_example/preset_gallery.dart';
import 'package:flutter_lyric_example/show_lyric.dart';
import 'package:flutter_lyric_example/spatial_player.dart';
import 'package:flutter_lyric_example/studio.dart';
import 'package:flutter_lyric_example/studio_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

const _vocalStart = Duration(milliseconds: 10615);
const _duration = Duration(milliseconds: 173662);
const _gaps = [
  (0, Duration.zero, _vocalStart),
  (16, Duration(milliseconds: 70310), Duration(milliseconds: 84580)),
];

RenderLyricViewport _viewport(WidgetTester tester) =>
    tester.renderObject<RenderLyricViewport>(find.byType(LyricViewport));

class _LineCanvas implements Canvas {
  final endpoints = <Offset>[];
  @override
  void drawLine(Offset a, Offset b, Paint paint) => endpoints.addAll([a, b]);
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

// Compare the same projection in the two differently sized layouts.
List<Offset> _strokes(WidgetTester tester) {
  final canvas = _LineCanvas();
  _viewport(tester).session.paintCameraLines(canvas, const Size(800, 480));
  return canvas.endpoints;
}

class _Player implements AudioPlayer {
  final _states = StreamController<PlayerState>.broadcast(sync: true);
  final _positions = StreamController<Duration>.broadcast(sync: true);
  final _events = StreamController<PlayerEvent>.broadcast(sync: true);
  final _jumps = StreamController<PositionDiscontinuity>.broadcast(sync: true);
  final _errors = StreamController<PlayerException>.broadcast(sync: true);
  final assets = <String>[];
  Completer<void>? pendingLoad;

  @override
  Duration position = Duration.zero;
  @override
  bool playing = false;
  @override
  ProcessingState processingState = ProcessingState.idle;
  @override
  AudioSource? audioSource;
  @override
  int? get currentIndex => 0;
  @override
  Stream<PlayerState> get playerStateStream => _states.stream;
  @override
  Stream<Duration> get positionStream => _positions.stream;
  @override
  Stream<PlayerEvent> get playerEventStream => _events.stream;
  @override
  Stream<PositionDiscontinuity> get positionDiscontinuityStream =>
      _jumps.stream;
  @override
  Stream<PlayerException> get errorStream => _errors.stream;

  void _emit() {
    _events.add(PlayerEvent(playing: playing));
    _states.add(PlayerState(playing, processingState));
    _positions.add(position);
  }

  @override
  Future<Duration?> setAsset(
    String assetPath, {
    String? package,
    bool preload = true,
    Duration? initialPosition,
    dynamic tag,
  }) async {
    assets.add(assetPath);
    audioSource = AudioSource.uri(Uri.parse('asset:///$assetPath'));
    processingState = ProcessingState.loading;
    _emit();
    final pending = pendingLoad;
    pendingLoad = null;
    await pending?.future;
    position = initialPosition ?? position;
    processingState = ProcessingState.ready;
    _emit();
    return _duration;
  }

  @override
  Future<void> play() async {
    playing = true;
    _emit();
  }

  @override
  Future<void> pause() async {
    playing = false;
    _emit();
  }

  void complete(Duration duration) {
    position = duration;
    processingState = ProcessingState.completed;
    _emit();
  }

  @override
  Future<void> stop() async {
    playing = false;
    processingState = ProcessingState.idle;
    _emit();
  }

  @override
  Future<void> seek(Duration? value, {int? index}) async {
    final previous = PlaybackEvent(updatePosition: position);
    position = value ?? Duration.zero;
    _emit();
    _jumps.add(
      PositionDiscontinuity(
        PositionDiscontinuityReason.seek,
        previous,
        PlaybackEvent(updatePosition: position),
      ),
    );
  }

  @override
  Future<void> dispose() async {
    await Future.wait([
      _states.close(),
      _positions.close(),
      _events.close(),
      _jumps.close(),
      _errors.close(),
    ]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

PlaybackControls controls(WidgetTester tester) =>
    tester.widget<PlaybackControls>(find.byType(PlaybackControls));

Future<void> waitFor(WidgetTester tester, bool Function() condition) async {
  await tester.pump();
  for (var i = 0; i < 100 && !condition(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  expect(condition(), isTrue);
  await tester.pump(const Duration(milliseconds: 500));
}

Future<_Player> _mount(
  WidgetTester tester,
  Size size, {
  Locale systemLocale = const Locale('en', 'US'),
}) async {
  tester.platformDispatcher.localesTestValue = [systemLocale];
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final player = _Player();
  await tester.pumpWidget(
    MyApp(player: player, initialLanguage: await StudioLanguage.load()),
  );
  await waitFor(tester, () => !controls(tester).loading);
  expect(controls(tester).error, isNull);
  return player;
}

// The default Apple Music preset has continuous Character Float repainting.
Future<void> pumpStudio(WidgetTester tester) async {
  await tester.pump();
  for (var frame = 0; frame < 75; frame++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> changeLanguage(
  WidgetTester tester,
  StudioLanguage language,
) async {
  await tester.tap(find.byKey(const ValueKey('studio-language')));
  await pumpStudio(tester);
  await tester.tap(find.byKey(ValueKey('language-${language.name}')));
  await pumpStudio(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // Cached asset futures belong to this widget test's fake clock.
    addTearDown(rootBundle.clear);
    final original = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = original);
  });

  test(
    'Beyond the Mirror has audio, ordered word timings and translations',
    () async {
      final document = await beyondTheMirror.loadLyrics();
      expect(document.title, beyondTheMirror.title);
      expect(document.lines, hasLength(40));
      expect(document.vocalStart, _vocalStart);
      expect(document.lines.first.start, _vocalStart);
      var wordCount = 0;
      var previousEnd = Duration.zero;
      for (final line in document.lines) {
        expect(line.translation, isNotEmpty);
        final words = line.words!;
        expect(words.map((word) => word.text).join(), line.text);
        expect(words.first.start, line.start);
        expect(words.last.end, line.end);
        for (final word in words) {
          expect(word.start, greaterThanOrEqualTo(previousEnd));
          expect(word.end, greaterThan(word.start));
          previousEnd = word.end!;
          wordCount++;
        }
      }
      expect(wordCount, 258);
      expect(previousEnd, lessThanOrEqualTo(_duration));
      expect(
        (await rootBundle.load(beyondTheMirror.audioAsset)).lengthInBytes,
        greaterThan(0),
      );
    },
  );

  testWidgets(
    'replay and seek reopen a completed track at the requested position',
    (tester) async {
      final player = await _mount(tester, const Size(390, 844));
      final song = controls(tester).song;
      controls(tester).onPlay();
      await tester.pump();
      player.complete(controls(tester).duration);
      await tester.pump();
      expect(controls(tester).playing, isFalse);
      controls(tester).onPlay();
      await waitFor(tester, () => controls(tester).playing);
      expect(player.position, Duration.zero);
      expect(player.processingState, ProcessingState.ready);
      player.complete(controls(tester).duration);
      await tester.pump();
      const target = Duration(seconds: 24);
      controls(tester).onSeek(target);
      await waitFor(tester, () => controls(tester).position == target);
      expect(player.position, target);
      expect(player.processingState, ProcessingState.ready);
      expect(controls(tester).playing, isFalse);
      expect(player.assets, List.filled(3, song.audioAsset));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Plain LRC preview and transport use the same clock', (
    tester,
  ) async {
    final player = await _mount(tester, const Size(390, 844));
    await tester.tap(find.byKey(const ValueKey('timing-mode')));
    await pumpStudio(tester);
    await tester.tap(find.text('Plain LRC').last);
    await pumpStudio(tester);
    expect(_viewport(tester).session.countdownFrame, isNull);
    controls(tester).onPlay();
    await tester.pump();
    expect(_viewport(tester).session.countdownFrame?.nextIndex, 0);
    final preview = tester.widget<LyricView>(find.byType(LyricView)).controller;
    expect(preview.document!.lines.first.words, isNull);
    player.position = const Duration(seconds: 31);
    player._positions.add(player.position);
    await tester.pump(const Duration(milliseconds: 16));
    expect(preview.position, player.position);
    expect(controls(tester).position, player.position);
    await tester.tap(find.byTooltip('Compare with original'));
    await pumpStudio(tester);
    expect(controls(tester).playing, isTrue);
    expect(controls(tester).position, player.position);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('only playback starts dots, even after a seek into a break', (
    tester,
  ) async {
    final player = await _mount(tester, const Size(390, 844));
    final view = _viewport(tester).session;
    final (index, _, end) = _gaps.last;
    controls(tester).onSeek(end - const Duration(seconds: 2));
    await pumpStudio(tester);
    expect(view.countdownNextIndex, index);
    expect(view.paintRows.map((row) => row.index), contains(index));
    expect(view.layout!.countdownExtent, 0);
    expect(view.countdownFrame, isNull);
    expect(find.byType(LyricViewport), isNot(paints..circle()));

    player.processingState = ProcessingState.buffering;
    controls(tester).onPlay();
    await tester.pump();
    expect(player.playing, isTrue);
    expect(view.countdownFrame, isNull);
    player.processingState = ProcessingState.ready;
    player._emit();
    await pumpStudio(tester);
    expect(view.countdownFrame!.dotProgress, closeTo(1 / 3, .001));
    expect(find.byType(LyricViewport), paintsExactlyCountTimes(#drawCircle, 3));
    controls(tester).onPlay();
    await pumpStudio(tester);
    expect(player.playing, isFalse);
    expect(view.countdownFrame!.dotProgress, closeTo(1 / 3, .001));
  });

  testWidgets('paused dots follow preset and timing changes until a new song', (
    tester,
  ) async {
    await _mount(tester, const Size(390, 844));
    final parent = _viewport(tester).session.controller;
    controls(tester).onPlay();
    await tester.pump();
    controls(tester).onPlay();
    await tester.pump();
    controls(tester).onSeek(_vocalStart - const Duration(milliseconds: 1500));
    await pumpStudio(tester);
    final state = tester
        .widget<PresetGallery>(find.byType(PresetGallery))
        .state;
    state.select(state.catalog.singleWhere((item) => item.id == 'aurora'));
    await pumpStudio(tester);
    expect(_viewport(tester).session.countdownFrame!.dotProgress, .5);

    // Plain LRC first appears after the user has paused the original timing.
    await tester.tap(find.byKey(const ValueKey('timing-mode')));
    await pumpStudio(tester);
    await tester.tap(find.text('Plain LRC').last);
    await pumpStudio(tester);
    final preview = _viewport(tester).session;
    expect(preview.controller, isNot(same(parent)));
    expect(preview.controller.isAdvancing, isFalse);
    expect(preview.countdownFrame!.dotProgress, .5);
    controls(tester).onSeek(Duration.zero);
    await pumpStudio(tester);
    expect(preview.countdownFrame!.dotProgress, 0);
    parent.load('[00:10]Replacement');
    await pumpStudio(tester);
    expect(preview.displayLine?.text, 'Replacement');
    expect(preview.countdownFrame, isNull);
    expect(preview.layout!.countdownExtent, 0);
  });

  for (final layoutMode in LyricLayoutMode.values) {
    testWidgets('intro and interlude countdowns follow seeks in $layoutMode', (
      tester,
    ) async {
      await _mount(tester, const Size(1600, 1000));
      final state = tester
          .widget<PresetGallery>(find.byType(PresetGallery))
          .state;
      final countdown = state.preset.countdown;
      state.update(
        state.preset.copyWith(
          layout: state.preset.layout.copyWith(layoutMode: layoutMode),
        ),
      );
      final view = _viewport(tester).session;
      await pumpStudio(tester);
      expect(view.countdownNextIndex, 0);
      expect(view.paintRows.first.index, 0);
      expect(view.countdownFrame, isNull);
      expect(view.layout!.countdownExtent, 0);
      expect(find.byType(LyricViewport), isNot(paints..circle()));
      controls(tester).onPlay();
      for (final (index, start, end) in _gaps) {
        if (index != 0) {
          controls(tester).onSeek(start - const Duration(milliseconds: 1));
          await pumpStudio(tester);
          expect(view.hasCountdown, isFalse);
          controls(tester).onSeek(start);
        }
        await pumpStudio(tester);
        final frame = view.countdownFrame!;
        expect(frame.isIntro, index == 0);
        expect(frame.gapStart, start);
        expect(frame.gapEnd, end);
        expect(frame.displayStart, start);
        expect(frame.nextIndex, index);
        final preview = view.paintRows.firstWhere((row) => row.index == index);
        expect(preview.sigma, 0);
        expect(preview.visual.opacity, 1);
        expect(preview.visual.activity, 0);
        expect(
          find.byType(LyricViewport),
          paintsExactlyCountTimes(#drawCircle, 3),
        );
        expect(
          frame.rect.center.dy,
          closeTo(
            state.preset.layout.activeAnchor.resolve(view.size.height),
            .01,
          ),
        );
        expect(
          frame.rect.bottom + countdown.spacing,
          closeTo(view.lineRect(index).top, .01),
        );

        controls(tester).onSeek(end);
        await pumpStudio(tester);
        expect(view.hasCountdown, isFalse);
        expect(view.controller.activeLineIndex, index);
        expect(view.activity(index), 1);

        controls(tester).onSeek(start);
        await pumpStudio(tester);
        expect(view.hasCountdown, isTrue);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final demo in demoPresets) {
    if (demo.preset.displayMode != LyricDisplayMode.activeLine) continue;
    testWidgets('${demo.id} previews each gap in place without dots', (
      tester,
    ) async {
      await _mount(tester, const Size(390, 844));
      final state = tester
          .widget<PresetGallery>(find.byType(PresetGallery))
          .state;
      controls(tester).onPlay();
      await tester.pump();
      controls(tester).onPlay();
      await tester.pump();
      state.select(demo);
      await pumpStudio(tester);
      final view = _viewport(tester).session;
      for (final (index, start, end) in _gaps) {
        controls(tester).onSeek(start);
        await tester.pump();
        expect(view.countdownNextIndex, index);
        expect(view.paintRows.single.index, index);
        expect(view.activity(index), 0);
        expect(view.countdownFrame, isNull);
        expect(view.layout!.countdownExtent, 0);
        expect(find.byType(LyricViewport), isNot(paints..circle()));

        controls(tester).onSeek(end - const Duration(milliseconds: 1));
        await tester.pump();
        final preview = view.contentRect(index);
        controls(tester).onSeek(end);
        await tester.pump();
        expect(view.controller.activeLineIndex, index);
        expect(view.activity(index), 1);
        expect(
          view.contentRect(index),
          rectMoreOrLessEquals(preview, epsilon: 1),
        );
      }
    });
  }

  for (final size in [const Size(320, 568), const Size(1600, 1000)]) {
    testWidgets('playback and drafts survive timing preview changes at $size', (
      tester,
    ) async {
      final player = await _mount(tester, size);
      expect(controls(tester).song, beyondTheMirror);
      expect(controls(tester).duration, _duration);
      expect(find.text(beyondTheMirror.title), findsOneWidget);
      expect(find.byKey(const ValueKey('song-selector')), findsNothing);
      final parent = tester
          .widget<LyricStudio>(find.byType(LyricStudio))
          .controller;
      final state = tester
          .widget<PresetGallery>(find.byType(PresetGallery))
          .state;
      state.update(
        state.preset.copyWith(
          layout: state.preset.layout.copyWith(lineSpacing: 47),
        ),
      );
      final draft = state.preset;
      const target = Duration(seconds: 40);
      controls(tester).onSeek(target);
      controls(tester).onPlay();
      await tester.pump();
      expect(player.playing, isTrue);

      await tester.tap(find.byKey(const ValueKey('timing-mode')));
      await pumpStudio(tester);
      await tester.tap(find.text('Plain LRC').last);
      await pumpStudio(tester);
      final preview = tester
          .widget<LyricView>(find.byType(LyricView))
          .controller;
      expect(parent.activeLine!.words, isNotEmpty);
      expect(preview.activeLine!.words, isNull);
      expect(preview.activeLine!.translation, parent.activeLine!.translation);
      expect(preview.document!.vocalStart, _vocalStart);
      expect(preview.position, target);
      expect(controls(tester).playing, isTrue);

      controls(tester).onPlay();
      await tester.pump();
      expect(player.playing, isFalse);
      await tester.tap(find.byKey(const ValueKey('timing-mode')));
      await pumpStudio(tester);
      await tester.tap(find.text('Original word timing').last);
      await pumpStudio(tester);
      expect(
        tester.widget<LyricView>(find.byType(LyricView)).controller,
        same(parent),
      );
      expect(controls(tester).playing, isFalse);
      expect(controls(tester).position, target);
      expect(player.assets, [beyondTheMirror.audioAsset]);
      expect(state.preset, same(draft));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'immersive player keeps the active track, timing and play state',
    (tester) async {
      final player = await _mount(tester, const Size(390, 844));
      final state = tester
          .widget<PresetGallery>(find.byType(PresetGallery))
          .state;
      state.select(state.catalog.singleWhere((item) => item.id == 'spatial'));
      await tester.pumpAndSettle();
      String? skyCover() =>
          tester.widget<SpatialSky>(find.byType(SpatialSky)).coverAsset;
      expect(skyCover(), beyondTheMirror.coverAsset);
      await tester.tap(find.byKey(const ValueKey('timing-mode')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Plain LRC').last);
      await tester.pumpAndSettle();
      LyricController current() =>
          tester.widget<LyricView>(find.byType(LyricView)).controller;
      final preview = current();
      controls(tester).onSeek(const Duration(seconds: 25));
      controls(tester).onPlay();
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('open-spatial-player')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(skyCover(), beyondTheMirror.coverAsset);
      expect(current(), same(preview));
      expect(player.playing, isTrue);
      expect(controls(tester).playing, isTrue);
      expect(controls(tester).position, const Duration(seconds: 25));
      expect(controls(tester).song, beyondTheMirror);
      expect(current().document!.lines.first.words, isNull);
      await tester.tap(find.byKey(const ValueKey('exit-spatial-player')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(controls(tester).playing, isTrue);
      expect(controls(tester).song, beyondTheMirror);
      expect(skyCover(), beyondTheMirror.coverAsset);
      expect(current(), same(preview));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Mist keeps room for the anchor guide at 200% on a small phone', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _mount(tester, const Size(320, 568));
    await tester.tap(find.byTooltip('Anchor guide'));
    final state = tester
        .widget<PresetGallery>(find.byType(PresetGallery))
        .state;
    state.select(state.catalog.singleWhere((item) => item.isMist));
    await tester.pumpAndSettle();
    void expectUsableStage() {
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(LyricViewport)).height,
        greaterThanOrEqualTo(48),
      );
      expect(find.text('Anchor'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('playback-slider')).hitTestable(),
        findsOneWidget,
      );
    }

    expectUsableStage();
    expect(
      find.byKey(const ValueKey('mist-palette')).hitTestable(),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Compare with original'));
    await tester.pumpAndSettle();
    expectUsableStage();
    expect(find.byTooltip('Back to preview').hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Mist holds the last lyric until the player completes', (
    tester,
  ) async {
    final player = await _mount(tester, const Size(390, 844));
    final state = tester
        .widget<PresetGallery>(find.byType(PresetGallery))
        .state;
    state.select(state.catalog.singleWhere((item) => item.isMist));
    await tester.pumpAndSettle();
    final outro = controls(tester).duration - const Duration(seconds: 1);
    controls(tester).onSeek(outro);
    await tester.pumpAndSettle();
    void expectLastLine() {
      final session = _viewport(tester).session;
      final lines = session.controller.document!.lines;
      expect(
        session.controller.effectivePosition,
        greaterThan(lines.last.end!),
      );
      expect(session.paintRows.single.index, lines.length - 1);
      expect(session.paintRows.single.visual.opacity, 1);
      expect(
        tester.widget<SpatialOutro>(find.byType(SpatialOutro)).completed,
        isFalse,
      );
    }

    expectLastLine();
    await tester.tap(find.byKey(const ValueKey('open-spatial-player')));
    await tester.pumpAndSettle();
    expectLastLine();
    player.complete(controls(tester).duration);
    await tester.pumpAndSettle();
    expect(
      tester.widget<SpatialOutro>(find.byType(SpatialOutro)).completed,
      isTrue,
    );
    controls(tester).onSeek(outro);
    await waitFor(tester, () => !controls(tester).loading);
    expectLastLine();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Mist in scrolling mode stays interactive after completion', (
    tester,
  ) async {
    final player = await _mount(tester, const Size(1440, 1000));
    final state = tester
        .widget<PresetGallery>(find.byType(PresetGallery))
        .state;
    state.select(state.catalog.singleWhere((item) => item.isMist));
    player.complete(controls(tester).duration);
    await tester.pumpAndSettle();
    expect(find.byType(SpatialOutro), findsOneWidget);

    state.setDisplayMode(LyricDisplayMode.scrollable);
    state.update(
      state.preset.copyWith(
        interaction: state.preset.interaction.copyWith(interactive: true),
      ),
    );
    await tester.pump();
    expect(find.byType(SpatialOutro), findsNothing);
    final viewport = find.byType(LyricViewport);
    expect(viewport.hitTestable(), findsOneWidget);
    await tester.drag(viewport, const Offset(0, 80));
    await tester.pump();
    expect(_viewport(tester).session.following, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Mist beam and transport use the same clock in plain LRC', (
    tester,
  ) async {
    final player = await _mount(tester, const Size(390, 844));
    final state = tester
        .widget<PresetGallery>(find.byType(PresetGallery))
        .state;
    state.select(state.catalog.singleWhere((item) => item.isMist));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('timing-mode')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plain LRC').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('mist-palette')));
    await tester.tap(find.byKey(const ValueKey('open-spatial-player')));
    await tester.pumpAndSettle();
    controls(tester).onPlay();
    await tester.pump();
    final beam = tester.widget<MistBeam>(find.byType(MistBeam));
    expect(beam.controller.document!.lines.first.words, isNull);
    player.position = const Duration(seconds: 31);
    player._positions.add(player.position);
    await tester.pump(const Duration(milliseconds: 16));
    expect(beam.controller.position, player.position);
    expect(controls(tester).position, player.position);
    expect(beam.duration, controls(tester).duration);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('immersive switches preserve moving and paused strokes', (
    tester,
  ) async {
    await _mount(tester, const Size(390, 844));
    final state = tester
        .widget<PresetGallery>(find.byType(PresetGallery))
        .state;
    state.select(state.catalog.singleWhere((item) => item.id == 'spatial'));
    await tester.pumpAndSettle();
    final view = find.byType(LyricView);
    Future<void> switchMode(String action) async {
      final before = _strokes(tester);
      await tester.tap(find.byKey(ValueKey('$action-spatial-player')));
      await tester.pump();
      expect(
        find.byType(SpatialPlayer),
        action == 'open' ? findsOneWidget : findsNothing,
      );
      expect(_strokes(tester), before);
      expect(view, paints..line());
      expect(
        tester.widget<LyricView>(view).controller.attachedViewIds,
        hasLength(1),
      );
    }

    controls(tester).onSeek(const Duration(seconds: 12));
    await tester.pumpAndSettle();
    controls(tester).onPlay();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 280));
    final entering = _strokes(tester);
    expect(entering, isNotEmpty);
    await switchMode('open');
    controls(tester).onPlay();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(_strokes(tester), entering);
    await switchMode('exit');
    controls(tester).onPlay();
    await tester.pump();
    expect(_strokes(tester), entering);
    await tester.pump(const Duration(milliseconds: 450));
    final full = _strokes(tester);
    expect(full, isNot(entering));
    await switchMode('open');
    await tester.pump(const Duration(milliseconds: 100));
    await switchMode('exit');
    expect(_strokes(tester), full);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('both spatial modes react to completion, replay and seeking', (
    tester,
  ) async {
    final player = await _mount(tester, const Size(390, 844));
    final state = tester
        .widget<PresetGallery>(find.byType(PresetGallery))
        .state;
    state.select(state.catalog.singleWhere((item) => item.id == 'spatial'));
    await tester.pumpAndSettle();
    bool completed() =>
        tester.widget<SpatialSky>(find.byType(SpatialSky)).completed;

    final view = find.byType(LyricView);
    expect(view, isNot(paints..line()));
    controls(tester).onSeek(const Duration(seconds: 12));
    await tester.pumpAndSettle();
    expect(view, isNot(paints..line()));
    controls(tester).onPlay();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));
    expect(view, paints..line());
    controls(tester).onPlay();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(view, paints..line());
    await tester.pumpAndSettle();
    expect(view, paints..line());
    expect(player.playing, isFalse);
    expect(completed(), isFalse);

    controls(tester).onPlay();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));
    expect(view, paints..line());
    player.complete(controls(tester).duration);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(view, paints..line());
    await tester.pump(const Duration(milliseconds: 400));
    expect(view, isNot(paints..line()));
    expect(state.preset.effects.camera.showLines, isTrue);
    expect(player.playing, isTrue);
    expect(controls(tester).playing, isFalse);
    expect(completed(), isTrue);
    await tester.tap(find.byKey(const ValueKey('open-spatial-player')));
    await tester.pump();
    expect(find.byType(SpatialPlayer), findsOneWidget);
    expect(completed(), isTrue);
    expect(view, isNot(paints..line()));

    controls(tester).onPlay();
    await waitFor(tester, () => controls(tester).playing);
    expect(player.position, Duration.zero);
    expect(player.assets, [
      beyondTheMirror.audioAsset,
      beyondTheMirror.audioAsset,
    ]);
    expect(controls(tester).playing, isTrue);
    expect(completed(), isFalse);
    controls(tester).onSeek(const Duration(seconds: 12));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));
    expect(view, paints..line());

    player.complete(controls(tester).duration);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(view, isNot(paints..line()));
    expect(completed(), isTrue);
    controls(tester).onSeek(const Duration(seconds: 12));
    await waitFor(tester, () => !controls(tester).loading);
    expect(controls(tester).song, beyondTheMirror);
    expect(controls(tester).playing, isFalse);
    expect(completed(), isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final size in const [Size(320, 568), Size(390, 844), Size(1600, 1000)]) {
    testWidgets('spatial lines cover the entire preview at $size', (
      tester,
    ) async {
      await _mount(tester, size);
      final state = tester
          .widget<PresetGallery>(find.byType(PresetGallery))
          .state;
      final view = find.byType(LyricView);
      final stage = tester.getRect(find.byType(ShowLyric));
      // Ordinary presets keep the header and footer outside the viewport.
      expect(tester.getRect(view).top, greaterThan(stage.top));
      expect(tester.getRect(view).bottom, lessThan(stage.bottom));

      state.select(state.catalog.singleWhere((item) => item.id == 'spatial'));
      await tester.pumpAndSettle();
      controls(tester).onSeek(const Duration(seconds: 12));
      controls(tester).onPlay();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final sky = tester.getRect(find.byType(SpatialSky));
      expect(tester.getRect(view), sky);
      expect(
        view,
        paints
          ..clipRect(rect: Offset.zero & sky.size)
          ..line(),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('both spatial previews share the sky without a cover column', (
    tester,
  ) async {
    await _mount(tester, const Size(1600, 1000));
    final state = tester
        .widget<PresetGallery>(find.byType(PresetGallery))
        .state;
    state.select(state.catalog.singleWhere((item) => item.id == 'spatial'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Compare with original'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('preview-cover')), findsNothing);
    expect(find.byKey(const ValueKey('preview-divider')), findsNothing);
    expect(find.byType(SpatialSky), findsNWidgets(2));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('landscape 3D previews preserve the lyric session on resize', (
    tester,
  ) async {
    await _mount(tester, const Size(1440, 940));
    final stageCover = find.byKey(const ValueKey('preview-cover'));
    final lyrics = find.byType(LyricView);
    final state = tester
        .widget<PresetGallery>(find.byType(PresetGallery))
        .state;
    final aurora = state.catalog.singleWhere((item) => item.id == 'aurora');
    final curved = state.catalog.singleWhere((item) => item.id == 'curved-3d');
    final curve = curved.preset.effects.edgeTransform;
    const pitch = LyricEdgeTransform(rotateX: 45);
    LyricEdgeTransform previewTransform() =>
        tester.widget<LyricView>(lyrics).preset!.effects.edgeTransform;
    void expectPreview(LyricEdgeTransform transform, {required bool onLeft}) {
      expect(
        tester.getCenter(lyrics).dx,
        onLeft
            ? lessThan(tester.getCenter(stageCover).dx)
            : greaterThan(tester.getCenter(stageCover).dx),
      );
      expect(previewTransform(), transform);
    }

    Future<void> swapSides() async {
      await tester.tap(find.byKey(const ValueKey('swap-preview-sides')));
      await tester.pump();
    }

    expect(stageCover, findsNothing);
    state.select(curved);
    await pumpStudio(tester);
    final session = _viewport(tester).session;
    expect(stageCover, findsOneWidget);
    expectPreview(curve, onLeft: false);
    await swapSides();
    expectPreview(curve.mirrored(), onLeft: true);
    expect(state.preset, same(curved.preset));
    expect(state.canUndo, isFalse);
    final width = tester.getSize(lyrics).width;
    await tester.drag(
      find.byKey(const ValueKey('preview-divider')),
      const Offset(50, 0),
    );
    await tester.pump();
    expect(tester.getSize(lyrics).width, greaterThan(width));
    state.select(aurora);
    state.update(
      state.preset.copyWith(
        effects: state.preset.effects.copyWith(edgeTransform: pitch),
      ),
    );
    await pumpStudio(tester);
    expectPreview(pitch, onLeft: false);
    await swapSides();
    expectPreview(pitch, onLeft: true);
    await swapSides();
    expectPreview(pitch, onLeft: false);
    state.select(curved);
    await pumpStudio(tester);
    expectPreview(curve.mirrored(), onLeft: true);
    expect(_viewport(tester).session, same(session));

    tester.view.physicalSize = const Size(800, 1040);
    await pumpStudio(tester);
    expect(stageCover, findsNothing);
    expect(previewTransform(), curve);
    tester.view.physicalSize = const Size(1024, 720);
    await pumpStudio(tester);
    expectPreview(curve.mirrored(), onLeft: true);
    expect(_viewport(tester).session, same(session));
    await swapSides();
    expectPreview(curve, onLeft: false);
    // Compare with flat lyrics at the same width on the 3D preset.
    final before = tester.getSize(lyrics);
    state.update(
      state.preset.copyWith(
        effects: state.preset.effects.copyWith(
          edgeTransform: const LyricEdgeTransform(),
        ),
      ),
    );
    await tester.pump();
    expect(stageCover, findsOneWidget);
    expect(tester.getSize(lyrics), before);
    expect(previewTransform().isIdentity, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    '3D preview keeps the swapped side and width across immersive playback',
    (tester) async {
      final player = await _mount(tester, const Size(1024, 720));
      final state = tester
          .widget<PresetGallery>(find.byType(PresetGallery))
          .state;
      final curved = state.catalog.singleWhere(
        (item) => item.id == 'curved-3d',
      );
      final lyrics = find.byType(LyricView);
      state.select(curved);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('swap-preview-sides')));
      await tester.pump();
      await tester.drag(
        find.byKey(const ValueKey('preview-divider')),
        const Offset(50, 0),
      );
      await tester.pump();
      final bounds = tester.getRect(lyrics);
      final mirrored = curved.preset.effects.edgeTransform.mirrored();
      expect(
        tester.widget<LyricView>(lyrics).preset!.effects.edgeTransform,
        mirrored,
      );

      state.select(state.catalog.singleWhere((item) => item.id == 'spatial'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('open-spatial-player')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('exit-spatial-player')));
      await tester.pump();
      state.select(curved);
      await tester.pump();
      expect(tester.getRect(lyrics), bounds);
      expect(
        tester.widget<LyricView>(lyrics).preset!.effects.edgeTransform,
        mirrored,
      );
      expect(state.preset, same(curved.preset));
      expect(state.canUndo, isFalse);
      expect(player.assets, hasLength(1));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'swapping mirrors only horizontal values and keeps the draft intact',
    (tester) async {
      await _mount(tester, const Size(1440, 940));
      final state = tester
          .widget<PresetGallery>(find.byType(PresetGallery))
          .state;
      state.select(state.catalog.singleWhere((item) => item.id == 'curved-3d'));
      await pumpStudio(tester);
      await tester.tap(find.byKey(const ValueKey('swap-preview-sides')));
      final cover = find.byKey(const ValueKey('preview-cover'));
      final draft = state.preset.copyWith(
        effects: state.preset.effects.copyWith(
          edgeTransform: const LyricEdgeTransform(
            rotateX: 45,
            rotateY: 32,
            rotateZ: -12,
            offsetX: 24,
            scale: .55,
          ),
        ),
      );
      state.update(draft);
      await tester.pump();
      expect(cover, findsOneWidget);
      final view = tester.widget<LyricView>(find.byType(LyricView));
      expect(
        view.preset!.effects.edgeTransform,
        const LyricEdgeTransform(
          rotateX: 45,
          rotateY: -32,
          rotateZ: 12,
          offsetX: -24,
          scale: .55,
        ),
      );
      expect(state.preset, same(draft));
      state.select(state.catalog.singleWhere((item) => item.id == 'aurora'));
      state.update(
        state.preset.copyWith(
          effects: state.preset.effects.copyWith(
            edgeTransform: const LyricEdgeTransform(rotateY: -16),
          ),
        ),
      );
      await pumpStudio(tester);
      expect(cover, findsOneWidget);
      state.beginGesture();
      state.update(
        state.preset.copyWith(
          effects: state.preset.effects.copyWith(
            edgeTransform: const LyricEdgeTransform(),
          ),
        ),
      );
      await tester.pump();
      expect(cover, findsOneWidget);
      state.endGesture();
      await tester.pump();
      expect(cover, findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('loading blocks commands and retry reloads the bundled song', (
    tester,
  ) async {
    final pending = Completer<void>();
    final player = _Player()..pendingLoad = pending;
    await tester.pumpWidget(MyApp(player: player));
    await waitFor(tester, () => player.assets.isNotEmpty);
    expect(controls(tester).loading, isTrue);
    expect(controls(tester).duration, Duration.zero);
    controls(tester).onPlay();
    controls(tester).onSeek(const Duration(seconds: 30));
    await tester.pump();
    expect(player.playing, isFalse);
    expect(player.position, Duration.zero);
    pending.completeError(StateError('Audio load failed'));
    await waitFor(tester, () => !controls(tester).loading);
    expect(find.text('Could not load the song.'), findsOneWidget);
    await changeLanguage(tester, StudioLanguage.chinese);
    expect(find.text('歌曲加载失败，请重试'), findsOneWidget);
    await tester.ensureVisible(find.text('重试'));
    await tester.pump();
    await tester.tap(find.text('重试'));
    await waitFor(tester, () => !controls(tester).loading);
    expect(controls(tester).error, isNull);
    expect(controls(tester).duration, _duration);
    expect(player.assets, [
      beyondTheMirror.audioAsset,
      beyondTheMirror.audioAsset,
    ]);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('retrying the same song clears an interrupted seek preview', (
    tester,
  ) async {
    final player = await _mount(tester, const Size(390, 844));
    final slider = find.byKey(const ValueKey('playback-slider'));
    final drag = await tester.startGesture(tester.getCenter(slider));
    await drag.moveBy(const Offset(30, 0));
    await tester.pump();
    expect(tester.widget<Slider>(slider).value, greaterThan(0));

    player._errors.add(PlayerException(1, 'Playback interrupted', 0));
    await tester.pump();
    expect(slider, findsNothing);
    await drag.up();
    await tester.pump();
    await tester.tap(find.text('Retry'));
    await waitFor(tester, () => !controls(tester).loading);
    expect(player.position, Duration.zero);
    expect(tester.widget<Slider>(slider).value, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('changing the progress layout keeps a live seek gesture', (
    tester,
  ) async {
    final player = await _mount(tester, const Size(620, 844));
    final state = tester
        .widget<PresetGallery>(find.byType(PresetGallery))
        .state;
    state.select(state.catalog.singleWhere((item) => item.id == 'spatial'));
    await tester.tap(find.byKey(const ValueKey('preset-filter-immersive')));
    await tester.pumpAndSettle();
    final slider = find.byKey(const ValueKey('playback-slider'));
    final drag = await tester.startGesture(tester.getCenter(slider));
    await drag.moveBy(const Offset(30, 0));
    await tester.pump();
    final preview = tester.widget<Slider>(slider).value;
    expect(preview, greaterThan(0));
    await tester.tap(find.byKey(const ValueKey('preset-mist')));
    await tester.pump();
    expect(state.selected.isMist, isTrue);
    expect(player.position, Duration.zero);
    await drag.up();
    await tester.pump();
    expect(player.position.inMilliseconds, preview.round());
    controls(tester).onSeek(const Duration(seconds: 11));
    await tester.pump();
    expect(tester.widget<Slider>(slider).value, 11000);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('resizing the player mid-drag keeps the current seek gesture', (
    tester,
  ) async {
    final player = await _mount(tester, const Size(390, 844));
    final slider = find.byKey(const ValueKey('playback-slider'));
    final drag = await tester.startGesture(tester.getCenter(slider));
    await drag.moveBy(const Offset(30, 0));
    await tester.pump();
    final preview = tester.widget<Slider>(slider).value;
    expect(preview, greaterThan(0));

    tester.view.physicalSize = const Size(680, 844);
    await tester.pump();
    expect(tester.widget<Slider>(slider).value, preview);
    expect(player.position, Duration.zero);
    await drag.up();
    await tester.pump();
    expect(player.position.inMilliseconds, preview.round());
    expect(tester.widget<Slider>(slider).value, player.position.inMilliseconds);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'system language order takes priority over an exact locale match',
    (tester) async {
      await _mount(tester, const Size(390, 844));
      final dispatcher = tester.platformDispatcher;
      const french = Locale('fr', 'FR');
      const preferChinese = [french, Locale('zh', 'CN'), Locale('en')];
      const preferEnglish = [french, Locale('en', 'GB'), Locale('zh')];
      dispatcher.localesTestValue = preferChinese;
      await pumpStudio(tester);
      expect(find.byTooltip('界面语言'), findsOneWidget);
      dispatcher.localesTestValue = preferEnglish;
      await pumpStudio(tester);
      expect(find.byTooltip('Language'), findsOneWidget);
      await changeLanguage(tester, StudioLanguage.english);
      dispatcher.localesTestValue = preferChinese;
      await pumpStudio(tester);
      expect(find.byTooltip('Language'), findsOneWidget);
      await changeLanguage(tester, StudioLanguage.system);
      expect(find.byTooltip('界面语言'), findsOneWidget);
      dispatcher.localesTestValue = const [];
      await pumpStudio(tester);
      expect(find.byTooltip('Language'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'language follows the system unless a saved choice overrides it',
    (tester) async {
      const size = Size(320, 568);
      const chinese = Locale.fromSubtags(
        languageCode: 'zh',
        scriptCode: 'Hans',
        countryCode: 'CN',
      );
      await _mount(tester, size, systemLocale: chinese);
      expect(find.byTooltip('界面语言'), findsOneWidget);
      expect(find.text('调节'), findsOneWidget);

      tester.platformDispatcher.localesTestValue = const [Locale('fr', 'FR')];
      await pumpStudio(tester);
      expect(find.text('Edit'), findsOneWidget);
      expect(find.byTooltip('Play').hitTestable(), findsOneWidget);
      expect(
        find.byKey(const ValueKey('playback-slider')).hitTestable(),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Compare with original'));
      await pumpStudio(tester);
      expect(find.text('Original'), findsOneWidget);
      await tester.tap(find.text('Back'));
      await pumpStudio(tester);
      await changeLanguage(tester, StudioLanguage.chinese);
      expect(find.text('调节'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await _mount(tester, size);
      expect(find.byTooltip('界面语言'), findsOneWidget);
      await changeLanguage(tester, StudioLanguage.system);
      expect(find.byTooltip('Language'), findsOneWidget);
      expect(await StudioLanguage.load(), StudioLanguage.system);
      tester.platformDispatcher.localesTestValue = const [chinese];
      await pumpStudio(tester);
      expect(find.byTooltip('界面语言'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'switching language keeps the player, LRC preview, draft and inspector tab',
    (tester) async {
      final player = await _mount(
        tester,
        const Size(1600, 1000),
        systemLocale: const Locale('zh'),
      );
      expect(find.text('使用 Gemini 生成'), findsOneWidget);
      controls(tester).onSeek(const Duration(seconds: 30));
      await tester.pump();
      controls(tester).onPlay();
      await tester.pump();
      final moss = find.byKey(const ValueKey('preset-moss'));
      await tester.dragUntilVisible(
        moss,
        find.byType(PresetGallery),
        const Offset(0, -240),
      );
      await tester.pump();
      await tester.tap(moss);
      await pumpStudio(tester);
      final state = tester
          .widget<PresetGallery>(find.byType(PresetGallery))
          .state;
      state.update(
        state.preset.copyWith(
          layout: state.preset.layout.copyWith(lineSpacing: 41),
        ),
      );
      final draft = state.preset;
      await tester.tap(find.text('动效'));
      await tester.tap(find.byKey(const ValueKey('timing-mode')));
      await pumpStudio(tester);
      await tester.tap(find.text('普通 LRC').last);
      await pumpStudio(tester);
      final preview = tester
          .widget<LyricView>(find.byType(LyricView))
          .controller;
      expect(preview.document!.lines.first.words, isNull);

      await changeLanguage(tester, StudioLanguage.english);
      expect(await StudioLanguage.load(), StudioLanguage.english);
      expect(find.text('Plain LRC'), findsOneWidget);
      expect(find.text('Generated with Gemini'), findsOneWidget);
      expect(find.text('Line transition'), findsOneWidget);
      expect(find.text('Moss'), findsWidgets);
      expect(find.text('Copy config'), findsOneWidget);
      expect(find.byTooltip('Pause'), findsOneWidget);
      expect(
        tester.widget<LyricView>(find.byType(LyricView)).controller,
        same(preview),
      );
      expect(
        tester.widget<PresetGallery>(find.byType(PresetGallery)).state.preset,
        same(draft),
      );
      expect(player.assets, [beyondTheMirror.audioAsset]);
      expect(player.position, const Duration(seconds: 30));
      expect(player.playing, isTrue);
      await tester.tap(find.byTooltip('Undo'));
      await pumpStudio(tester);
      expect(state.preset, state.selected.preset);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
