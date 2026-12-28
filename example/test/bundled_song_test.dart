// @dart=3.8

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric/src/view/lyric_viewport.dart';
import 'package:flutter_lyric_example/demo_songs.dart';
import 'package:flutter_lyric_example/main.dart';
import 'package:flutter_lyric_example/playback_controls.dart';
import 'package:flutter_lyric_example/preset_gallery.dart';
import 'package:flutter_lyric_example/studio.dart';
import 'package:flutter_lyric_example/studio_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

const _vocalStart = Duration(milliseconds: 10615);
const _duration = Duration(milliseconds: 173662);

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
    controls(tester).onPlay();
    await tester.pump();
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

  for (final layoutMode in LyricLayoutMode.values) {
    testWidgets('intro and interlude countdowns follow seeks in $layoutMode', (
      tester,
    ) async {
      await _mount(tester, const Size(1600, 1000));
      final state = tester
          .widget<PresetGallery>(find.byType(PresetGallery))
          .state;
      const countdown = LyricCountdown();
      state.update(
        state.preset.copyWith(layoutMode: layoutMode, countdown: countdown),
      );
      final view = tester
          .renderObject<RenderLyricViewport>(find.byType(LyricViewport))
          .session;
      for (final (index, start, end) in const [
        (0, Duration.zero, _vocalStart),
        (16, Duration(milliseconds: 70310), Duration(milliseconds: 84580)),
      ]) {
        final show = end - countdown.dotDuration;
        controls(tester).onSeek(show - const Duration(milliseconds: 1));
        await pumpStudio(tester);
        expect(view.hasCountdown, isFalse);

        controls(tester).onSeek(show);
        await pumpStudio(tester);
        final frame = view.countdownFrame!;
        expect(frame.isIntro, index == 0);
        expect(frame.gapStart, start);
        expect(frame.gapEnd, end);
        expect(frame.nextIndex, index);
        expect(
          frame.rect.center.dy,
          closeTo(state.preset.activeAnchor.resolve(view.size.height), .01),
        );
        expect(
          frame.rect.bottom + countdown.spacing,
          closeTo(view.lineRect(index).top, .01),
        );

        controls(tester).onSeek(end);
        await pumpStudio(tester);
        expect(view.hasCountdown, isFalse);
        expect(view.controller.activeLineIndex, index);

        controls(tester).onSeek(show);
        await pumpStudio(tester);
        expect(view.hasCountdown, isTrue);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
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
      state.update(state.preset.copyWith(lineSpacing: 47));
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
