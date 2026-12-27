// @dart=3.8

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric/src/model/lyric_gap.dart';
import 'package:flutter_lyric/src/view/lyric_viewport.dart';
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

RenderLyricViewport countdownViewport(WidgetTester tester) =>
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
  countdownViewport(
    tester,
  ).session.paintCameraLines(canvas, const Size(800, 480));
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
    return Duration(seconds: assetPath == stay.audioAsset ? 141 : 192);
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
  // Cached asset futures belong to this widget test's fake clock.
  addTearDown(rootBundle.clear);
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

Future<void> select(WidgetTester tester, DemoSong song) async {
  await tester.ensureVisible(find.byKey(const ValueKey('song-selector')));
  await tester.tap(find.byKey(const ValueKey('song-selector')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
  await tester.tap(find.byKey(ValueKey('song-${song.id}')));
  await waitFor(tester, () => !controls(tester).loading);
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
    final original = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = original);
  });

  test(
    'bundled songs load word timing, translations, artwork and audio',
    () async {
      expect(demoSongs, [beWhatYouWannaBe, stay]);
      for (final song in demoSongs) {
        final document = await song.loadLyrics();
        expect(document.lines, isNotEmpty);
        expect(
          document.lines.every((line) => line.words?.isNotEmpty ?? false),
          true,
        );
        expect(
          document.lines.any((line) => line.translation?.isNotEmpty ?? false),
          true,
        );
        expect(
          (await rootBundle.load(song.audioAsset)).lengthInBytes,
          greaterThan(0),
        );
        expect(
          (await rootBundle.load(song.coverAsset!)).lengthInBytes,
          greaterThan(0),
        );
      }
      expect((await stay.loadLyrics()).tags['ti'], stay.title);
      expect(
        (await stay.loadLyrics()).vocalStart,
        const Duration(milliseconds: 11438),
      );
    },
  );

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
      expect(skyCover(), beWhatYouWannaBe.coverAsset);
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
      expect(skyCover(), beWhatYouWannaBe.coverAsset);
      expect(current(), same(preview));
      expect(player.playing, isTrue);
      expect(controls(tester).playing, isTrue);
      expect(controls(tester).position, const Duration(seconds: 25));
      await select(tester, stay);
      expect(controls(tester).song, stay);
      expect(skyCover(), stay.coverAsset);
      expect(current().document!.lines.first.words, isNull);
      expect(controls(tester).playing, isTrue);
      await tester.tap(find.byKey(const ValueKey('exit-spatial-player')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(controls(tester).playing, isTrue);
      expect(controls(tester).song, stay);
      expect(skyCover(), stay.coverAsset);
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
    await select(tester, stay);
    final outro = controls(tester).duration - const Duration(seconds: 1);
    controls(tester).onSeek(outro);
    await tester.pumpAndSettle();
    void expectLastLine() {
      final session = countdownViewport(tester).session;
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
    await select(tester, stay);
    final next = tester.widget<MistBeam>(find.byType(MistBeam));
    expect(next.controller, same(beam.controller));
    expect(next.duration, controls(tester).duration);
    expect(controls(tester).song, stay);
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

    controls(tester).onSeek(const Duration(seconds: 2));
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

  testWidgets(
    'both spatial modes react to completion, replay and song changes',
    (tester) async {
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
      controls(tester).onSeek(const Duration(seconds: 2));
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
      expect(state.preset.camera.showLines, isTrue);
      expect(player.playing, isTrue);
      expect(controls(tester).playing, isFalse);
      expect(completed(), isTrue);
      await tester.tap(find.byKey(const ValueKey('open-spatial-player')));
      await tester.pump();
      expect(find.byType(SpatialPlayer), findsOneWidget);
      expect(completed(), isTrue);
      expect(view, isNot(paints..line()));

      controls(tester).onPlay();
      await tester.pump();
      expect(player.position, Duration.zero);
      expect(player.assets, [
        beWhatYouWannaBe.audioAsset,
        beWhatYouWannaBe.audioAsset,
      ]);
      expect(controls(tester).playing, isTrue);
      expect(completed(), isFalse);
      await tester.pump(const Duration(milliseconds: 750));
      expect(view, paints..line());

      player.complete(controls(tester).duration);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(view, isNot(paints..line()));
      expect(completed(), isTrue);
      await select(tester, stay);
      expect(controls(tester).song, stay);
      expect(controls(tester).playing, isFalse);
      expect(completed(), isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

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
      controls(tester).onSeek(const Duration(seconds: 2));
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
    void expectCovers(DemoSong song) {
      expect(find.byKey(const ValueKey('preview-cover')), findsNothing);
      expect(find.byKey(const ValueKey('preview-divider')), findsNothing);
      final skies = tester.widgetList<SpatialSky>(find.byType(SpatialSky));
      expect(skies.map((sky) => sky.coverAsset), [
        song.coverAsset,
        song.coverAsset,
      ]);
    }

    expectCovers(beWhatYouWannaBe);
    await select(tester, stay);
    await tester.pumpAndSettle();
    expectCovers(stay);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final (song, previousTs, startTs) in const [(stay, 7916, 11438)]) {
    test(
      '${song.title} has a full intro independent of credit timing',
      () async {
        final document = await song.loadLyrics();
        const config = LyricCountdown(breathDuration: Duration(minutes: 2));
        final timeline = LyricGapTimeline(document);
        final start = Duration(milliseconds: previousTs);
        final gap = timeline.at(Duration.zero, config)!;
        expect(gap.end - gap.start, Duration(milliseconds: startTs));
        expect(gap.start, Duration.zero);
        expect(timeline.at(start, config), same(gap));
        expect(document.lines[gap.nextIndex - 1].start, start);
        // Explicit credit ends nearly touch vocals, but do not shorten the gap.
        expect(
          (gap.end - document.lines[gap.nextIndex - 1].end!).inMilliseconds,
          lessThanOrEqualTo(10),
        );
      },
    );
    testWidgets('${song.title} intro countdown uses saved metadata', (
      tester,
    ) async {
      await _mount(tester, const Size(1600, 1000));
      await select(tester, song);
      final state = tester
          .widget<PresetGallery>(find.byType(PresetGallery))
          .state;
      state.update(state.preset.copyWith(countdown: const LyricCountdown()));
      controls(tester).onSeek(Duration(milliseconds: startTs - 3001));
      await pumpStudio(tester);
      expect(countdownViewport(tester).session.hasCountdown, isFalse);
      final view = tester
          .renderObject<RenderLyricViewport>(find.byType(LyricViewport))
          .session;
      final nextIndex = view.controller.document!.lines.indexWhere(
        (line) => line.start == Duration(milliseconds: startTs),
      );
      expect(
        view.lineRect(nextIndex).center.dy,
        greaterThan(state.preset.activeAnchor.resolve(view.size.height)),
      );
      controls(tester).onSeek(Duration(milliseconds: startTs - 3000));
      await pumpStudio(tester);
      expect(countdownViewport(tester).session.hasCountdown, isTrue);
      expect(view.countdownFrame!.gapStart, Duration.zero);
      expect(
        view.countdownFrame!.rect.center.dy,
        closeTo(state.preset.activeAnchor.resolve(view.size.height), .01),
      );
      expect(
        view.lineRect(nextIndex).top,
        greaterThan(view.countdownFrame!.rect.bottom),
      );
      controls(tester).onSeek(Duration(milliseconds: startTs));
      await pumpStudio(tester);
      expect(countdownViewport(tester).session.hasCountdown, isFalse);
      controls(tester).onSeek(Duration(milliseconds: startTs - 3000));
      await pumpStudio(tester);
      expect(countdownViewport(tester).session.hasCountdown, isTrue);
      await select(tester, beWhatYouWannaBe);
      await pumpStudio(tester);
      expect(countdownViewport(tester).session.hasCountdown, isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final layoutMode in LyricLayoutMode.values) {
    testWidgets(
      'STAY countdown follows the lyric flow through credits in $layoutMode',
      (tester) async {
        await _mount(tester, const Size(1600, 1000));
        await select(tester, stay);
        final state = tester
            .widget<PresetGallery>(find.byType(PresetGallery))
            .state;
        state.update(
          state.preset.copyWith(
            layoutMode: layoutMode,
            lineMotion: LyricPresets.appleMusic.lineMotion,
            countdown: const LyricCountdown(
              breathDuration: Duration(seconds: 10),
            ),
          ),
        );
        final view = tester
            .renderObject<RenderLyricViewport>(find.byType(LyricViewport))
            .session;
        for (final timestamp in [6217, 7916]) {
          controls(tester).onSeek(Duration(milliseconds: timestamp - 1));
          await pumpStudio(tester);
          final anchor = state.preset.activeAnchor.resolve(view.size.height);
          controls(tester).onSeek(Duration(milliseconds: timestamp));
          await tester.pump();
          expect(
            view.controller.activeLine!.start,
            Duration(milliseconds: timestamp),
          );
          for (var sample = 0; sample < 45; sample++) {
            final frame = view.countdownFrame!;
            expect(
              frame.rect.bottom + state.preset.countdown.spacing,
              closeTo(view.lineRect(frame.nextIndex).top, .01),
            );
            await tester.pump(const Duration(milliseconds: 16));
          }
          await pumpStudio(tester);
          expect(view.countdownFrame!.rect.center.dy, closeTo(anchor, .01));
        }
        controls(tester).onSeek(const Duration(milliseconds: 11438));
        await pumpStudio(tester);
        expect(countdownViewport(tester).session.hasCountdown, isFalse);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  for (final size in [const Size(320, 568), const Size(1600, 1000)]) {
    testWidgets(
      'switching preserves playback, LRC preview and drafts at $size',
      (tester) async {
        final player = await _mount(tester, size);
        final parent = tester
            .widget<LyricStudio>(find.byType(LyricStudio))
            .controller;
        final state = tester
            .widget<PresetGallery>(find.byType(PresetGallery))
            .state;
        state.update(state.preset.copyWith(lineSpacing: 47));
        final draft = state.preset;
        await tester.tap(find.byKey(const ValueKey('timing-mode')));
        await pumpStudio(tester);
        await tester.tap(find.text('Plain LRC').last);
        await pumpStudio(tester);
        controls(tester).onSeek(const Duration(seconds: 40));
        await tester.pump();

        await select(tester, stay);
        expect(controls(tester).song, stay);
        expect(controls(tester).playing, false);
        expect(controls(tester).position, Duration.zero);
        expect(controls(tester).duration, const Duration(seconds: 141));
        expect(player.assets.last, stay.audioAsset);
        expect(parent.document!.tags['ti'], stay.title);
        expect(parent.document!.lines.first.words, isNotEmpty);
        expect(
          parent.document!.vocalStart,
          const Duration(milliseconds: 11438),
        );
        final preview = tester
            .widget<LyricView>(find.byType(LyricView))
            .controller;
        expect(preview.document!.tags['ti'], stay.title);
        expect(preview.document!.lines.first.words, isNull);
        expect(preview.document!.vocalStart, parent.document!.vocalStart);
        expect(state.preset, same(draft));
        expect(find.text(stay.title), findsOneWidget);

        controls(tester).onPlay();
        await tester.pump();
        expect(player.playing, true);
        await select(tester, beWhatYouWannaBe);
        expect(controls(tester).song, beWhatYouWannaBe);
        expect(controls(tester).playing, true);
        expect(controls(tester).position, Duration.zero);
        expect(parent.document!.tags['ar'], 'Darin');
        expect(parent.document!.vocalStart, isNull);
        expect(preview.document!.tags['ar'], 'Darin');
        expect(state.preset, same(draft));
        final loads = player.assets.length;
        controls(tester).onSongSelected!(beWhatYouWannaBe);
        expect(player.assets.length, loads);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'landscape 3D previews follow the song and keep one lyric session',
    (tester) async {
      await _mount(tester, const Size(1440, 940));
      final stageCover = find.byKey(const ValueKey('preview-cover'));
      final lyrics = find.byType(LyricView);
      final state = tester
          .widget<PresetGallery>(find.byType(PresetGallery))
          .state;
      final aurora = state.catalog.singleWhere((item) => item.id == 'aurora');
      final curved = state.catalog.singleWhere(
        (item) => item.id == 'curved-3d',
      );
      final curve = curved.preset.edgeTransform;
      const pitch = LyricEdgeTransform(rotateX: 45);
      LyricEdgeTransform previewTransform() =>
          tester.widget<LyricView>(lyrics).preset!.edgeTransform;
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
      final session = countdownViewport(tester).session;
      expect(
        tester.widget<Image>(stageCover).image,
        AssetImage(beWhatYouWannaBe.coverAsset!),
      );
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
      state.update(state.preset.copyWith(edgeTransform: pitch));
      await pumpStudio(tester);
      expectPreview(pitch, onLeft: false);
      await swapSides();
      expectPreview(pitch, onLeft: true);
      await swapSides();
      expectPreview(pitch, onLeft: false);
      state.select(curved);
      await pumpStudio(tester);
      expectPreview(curve.mirrored(), onLeft: true);
      await select(tester, stay);
      await pumpStudio(tester);
      expect(
        tester.widget<Image>(stageCover).image,
        const AssetImage('assets/stay.webp'),
      );
      expect(countdownViewport(tester).session, same(session));

      tester.view.physicalSize = const Size(800, 1040);
      await pumpStudio(tester);
      expect(stageCover, findsNothing);
      expect(previewTransform(), curve);
      tester.view.physicalSize = const Size(1024, 720);
      await pumpStudio(tester);
      expectPreview(curve.mirrored(), onLeft: true);
      expect(countdownViewport(tester).session, same(session));
      await swapSides();
      expectPreview(curve, onLeft: false);
      // Compare with flat lyrics at the same width on the 3D preset.
      final before = tester.getSize(lyrics);
      state.update(
        state.preset.copyWith(edgeTransform: const LyricEdgeTransform()),
      );
      await tester.pump();
      expect(stageCover, findsOneWidget);
      expect(tester.getSize(lyrics), before);
      expect(previewTransform().isIdentity, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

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
      final mirrored = curved.preset.edgeTransform.mirrored();
      expect(tester.widget<LyricView>(lyrics).preset!.edgeTransform, mirrored);

      state.select(state.catalog.singleWhere((item) => item.id == 'spatial'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('open-spatial-player')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('exit-spatial-player')));
      await tester.pump();
      state.select(curved);
      await tester.pump();
      expect(tester.getRect(lyrics), bounds);
      expect(tester.widget<LyricView>(lyrics).preset!.edgeTransform, mirrored);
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
        edgeTransform: const LyricEdgeTransform(
          rotateX: 45,
          rotateY: 32,
          rotateZ: -12,
          offsetX: 24,
          scale: .55,
        ),
      );
      state.update(draft);
      await tester.pump();
      expect(cover, findsOneWidget);
      final view = tester.widget<LyricView>(find.byType(LyricView));
      expect(
        view.preset!.edgeTransform,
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
          edgeTransform: const LyricEdgeTransform(rotateY: -16),
        ),
      );
      await pumpStudio(tester);
      expect(cover, findsOneWidget);
      state.beginGesture();
      state.update(
        state.preset.copyWith(edgeTransform: const LyricEdgeTransform()),
      );
      await tester.pump();
      expect(cover, findsOneWidget);
      state.endGesture();
      await tester.pump();
      expect(cover, findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('loading blocks commands and retry reloads the selected song', (
    tester,
  ) async {
    final player = await _mount(tester, const Size(390, 844));
    final pending = Completer<void>();
    player.pendingLoad = pending;
    controls(tester).onSongSelected!(stay);
    await waitFor(tester, () => player.assets.last == stay.audioAsset);
    expect(controls(tester).loading, true);
    expect(controls(tester).duration, Duration.zero);
    expect(
      tester
          .widget<PopupMenuButton<DemoSong>>(
            find.byKey(const ValueKey('song-selector')),
          )
          .enabled,
      false,
    );
    controls(tester).onSongSelected!(beWhatYouWannaBe);
    controls(tester).onPlay();
    controls(tester).onSeek(const Duration(seconds: 30));
    await tester.pump();
    expect(controls(tester).song, stay);
    expect(player.playing, false);
    expect(player.position, Duration.zero);
    pending.completeError(StateError('Audio load failed'));
    await waitFor(tester, () => !controls(tester).loading);
    expect(controls(tester).error, isNotNull);
    expect(find.text('Could not load the song.'), findsOneWidget);
    await changeLanguage(tester, StudioLanguage.chinese);
    expect(find.text('歌曲加载失败，请重试'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await waitFor(tester, () => !controls(tester).loading);
    expect(controls(tester).error, isNull);
    expect(controls(tester).song, stay);
    expect(player.assets, [
      beWhatYouWannaBe.audioAsset,
      stay.audioAsset,
      stay.audioAsset,
    ]);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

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
      await select(tester, stay);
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
      state.update(state.preset.copyWith(lineSpacing: 41));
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
      expect(player.assets, [beWhatYouWannaBe.audioAsset, stay.audioAsset]);
      expect(player.position, const Duration(seconds: 30));
      expect(player.playing, isTrue);
      await tester.tap(find.byTooltip('Undo'));
      await pumpStudio(tester);
      expect(state.preset, state.selected.preset);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
