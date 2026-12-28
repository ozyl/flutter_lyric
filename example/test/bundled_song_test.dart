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
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';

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

Future<_Player> _mount(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final player = _Player();
  await tester.pumpWidget(MyApp(player: player));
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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
      expect(find.byTooltip('切换歌曲'), findsNothing);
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
      await tester.tap(find.text('普通 LRC').last);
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
      await tester.tap(find.text('原始逐字时间').last);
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
    expect(controls(tester).error, isNotNull);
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
}
