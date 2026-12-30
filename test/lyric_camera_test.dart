import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show ClipOp;
import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric/src/view/lyric_viewport.dart';
import 'package:flutter_lyric/src/view/lyric_view_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'test_support.dart';

class _RecordingCanvas implements Canvas {
  final lines = <Offset>[];
  final widths = <double>[];
  final colors = <Color>[];
  final lights = <Color>[];
  final glows = <Color>[];
  final dots = <PaintedDot>[];
  Matrix4? _projection;
  final clips = <Rect>[];
  int layers = 0;

  @override
  void clipRect(Rect rect,
      {ClipOp clipOp = ClipOp.intersect, bool doAntiAlias = true}) {
    expect(clipOp, ClipOp.intersect, reason: 'No cutout behind the text');
    clips.add(rect);
  }

  @override
  void saveLayer(Rect? bounds, Paint paint) {
    expect(paint.imageFilter, isNull);
    layers++;
  }

  @override
  void drawLine(Offset a, Offset b, Paint paint) {
    expect(a.isFinite && b.isFinite, isTrue);
    lines.addAll([a, b]);
    widths.add(paint.strokeWidth);
    colors.add(paint.color);
  }

  @override
  void transform(Float64List matrix4) =>
      _projection = Matrix4.fromFloat64List(matrix4);

  @override
  void drawCircle(Offset center, double radius, Paint paint) {
    lights.add(paint.color);
    final projection = _projection;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final bounds =
        projection == null ? rect : MatrixUtils.transformRect(projection, rect);
    dots.add(PaintedDot(bounds.center, bounds.height / 2, paint.color));
  }

  @override
  void drawRect(Rect rect, Paint paint) {
    if (paint.shader != null) glows.add(paint.color);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

List<Offset> _strokes(LyricViewSession state) {
  final canvas = _RecordingCanvas();
  state.painter!.paint(canvas, state.size);
  return canvas.lines;
}

// These previews switch off stroke lights so only countdown circles remain.
List<PaintedDot> _dots(LyricViewSession state) {
  final canvas = _RecordingCanvas();
  state.painter!.paint(canvas, state.size);
  return canvas.dots;
}

class _Player implements LyricProgressSource {
  final events = StreamController<void>.broadcast(sync: true);
  @override
  Stream<void> get changes => events.stream;
  @override
  Duration position = Duration.zero;
  @override
  bool isAdvancing = false;

  void play(bool value) {
    isAdvancing = value;
    events.add(null);
  }
}

void main() {
  final spatial = LyricPresets.cinema.copyWith(
      effects: LyricPresets.cinema.effects
          .copyWith(camera: const LyricCamera.spatial()));
  final spatialDots = spatial.copyWith(
      countdown: spatial.countdown.copyWith(showDotsInActiveLine: true));
  const lyrics = '[00:00]Here\n[00:03]There\n[00:06]Beyond';

  testWidgets('only a camera view owns the scene and its adjacent paragraph',
      (tester) async {
    final controller = LyricController()
      ..load(lyrics)
      ..setPosition(const Duration(milliseconds: 2800));
    addTearDown(controller.dispose);
    Future<void> show(LyricPreset preset) =>
        tester.pumpWidget(host(controller, preset: preset));
    await show(LyricPresets.aurora);
    final s = session(tester);
    expect(s.spatialScene, isNull);
    await show(LyricPresets.cinema);
    expect(s.spatialScene, isNull);
    await show(spatial);
    final scene = s.spatialScene!;
    expect(scene.peer!.firstIndex, 1);
    await show(LyricPresets.cinema);
    expect(session(tester), same(s));
    expect(s.spatialScene, isNull);
    expect(scene.peer, isNull);
    expect(scene.frame, isNull);
    expect(s.visibleIndices, [0]);
    await show(spatial);
    expect(s.spatialScene, isNot(same(scene)));
    expect(s.visibleIndices, [1, 0]);
  });

  testWidgets('paused entrance survives hidden routes and countdown seeks',
      (tester) async {
    final source = _Player()
      ..position = const Duration(seconds: 7)
      ..isAdvancing = true;
    addTearDown(source.events.close);
    final controller = LyricController(progressSource: source)
      ..load('[00:06]Here\n[00:09]There');
    addTearDown(controller.dispose);
    Future<void> show(bool enabled) => tester.pumpWidget(
        TickerMode(enabled: enabled, child: host(controller, preset: spatial)));
    await show(true);
    final s = session(tester);
    await tester.pump(const Duration(milliseconds: 280));
    source.play(false);
    await tester.pump();
    final paused = _strokes(s);
    expect(paused, isNotEmpty);
    await show(false);
    await tester.pump(const Duration(seconds: 3));
    await show(true);
    expect(_strokes(s), paused);
    source.position = const Duration(seconds: 5);
    source.play(false);
    await tester.pump();
    expect(s.hasCountdown, isTrue);
    expect(s.cameraFrame!.first, 0);
    expect(_strokes(s), isNotEmpty);
    source.position = const Duration(seconds: 7);
    source.play(false);
    await tester.pump();
    expect(_strokes(s), paused);
    expect(tester.binding.transientCallbackCount, 0);
    source.play(true);
    await tester.pump();
    expect(_strokes(s), paused);
    await tester.pump(const Duration(milliseconds: 420));
    expect(_strokes(s), isNot(paused));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a paused line toggle takes effect while the route is hidden',
      (tester) async {
    final source = _Player()
      ..position = const Duration(seconds: 1)
      ..isAdvancing = true;
    addTearDown(source.events.close);
    final controller = LyricController(progressSource: source)..load(lyrics);
    addTearDown(controller.dispose);
    Future<void> show({bool enabled = true, bool lines = true}) =>
        tester.pumpWidget(TickerMode(
            enabled: enabled,
            child: host(controller,
                preset: spatial.copyWith(
                    effects: spatial.effects.copyWith(
                        camera: spatial.effects.camera
                            .copyWith(showLines: lines))))));
    await show();
    final s = session(tester);
    await tester.pump(const Duration(milliseconds: 710));
    source.play(false);
    final visible = _strokes(s);
    expect(visible, isNotEmpty);
    await show(lines: false);
    await tester.pump(const Duration(milliseconds: 510));
    expect(_strokes(s), isEmpty);
    await show(enabled: false);
    await show();
    expect(_strokes(s), visible);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('completed line retraction detaches only the scene painter',
      (tester) async {
    final source = _Player()
      ..position = const Duration(seconds: 1)
      ..isAdvancing = true;
    addTearDown(source.events.close);
    final controller = LyricController(progressSource: source)..load(lyrics);
    addTearDown(controller.dispose);
    var builds = 0;
    Future<void> show(bool lines) => tester.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: LyricView(
            controller: controller,
            preset: spatial.copyWith(
                effects: spatial.effects.copyWith(
                    camera: spatial.effects.camera.copyWith(showLines: lines))),
            sceneBuilder: (context, child) {
              builds++;
              return child;
            },
          ),
        ));
    final layer =
        find.byWidgetPredicate((w) => w is CustomPaint && w.painter != null);
    await show(true);
    final s = session(tester);
    await tester.pump(const Duration(milliseconds: 700));
    await show(false);
    final before = builds;
    await tester.pump(const Duration(milliseconds: 250));
    expect(layer, findsOneWidget);
    // Dismissal is reported on the first tick past the 500ms endpoint.
    await tester.pump(const Duration(milliseconds: 266));
    expect(layer, findsNothing);
    source.position = const Duration(seconds: 2);
    await tester.pump();
    expect(layer, findsNothing);
    expect(builds, before);
    expect(session(tester), same(s));
    await show(true);
    expect(layer, findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final (motion, lyric, blank, ms) in [
    ('opening', '[00:00]Solo<00:10>', '[00:00.10]', 100),
    ('turn', '[00:00]First\n[00:02]Last<00:10>', '[00:02.10]', 2100),
  ]) {
    testWidgets('an early trailing blank preserves the final $motion',
        (tester) async {
      final boundary = Duration(milliseconds: ms);
      final controller = LyricController()
        ..load(lyric)
        ..setPosition(boundary);
      addTearDown(controller.dispose);
      await tester.pumpWidget(host(controller, preset: spatial));
      final s = session(tester);

      // At the same playback time the shot should match the uninterrupted cue.
      final last = controller.activeLineIndex!;
      final bounds = s.visibleIndices.map(s.cameraTextBounds).toList();
      final strokes = _strokes(s);
      Future<void> checkBoundary() async {
        controller.setPosition(boundary);
        await tester.pump();
        expect(controller.activeLineIndex, last + 1);
        expect(s.visibleIndices.map(s.cameraTextBounds), bounds);
        expect(_strokes(s), strokes);
      }

      controller
        ..load('$lyric\n$blank')
        ..setPosition(boundary - const Duration(milliseconds: 1));
      await tester.pump();
      await checkBoundary();
      controller.setPosition(const Duration(milliseconds: 10750));
      await tester.pump();
      expect(s.layoutFor(last), isNull);
      await checkBoundary();
    });
  }

  testWidgets('trailing silence lets the final lyric finish its flight',
      (tester) async {
    final controller = LyricController()..load('[00:00]Here\n[00:02]\n[00:08]');
    addTearDown(controller.dispose);
    int? tapped;
    await tester.pumpWidget(host(controller,
        preset: spatial.copyWith(
            interaction: spatial.interaction.copyWith(interactive: true)),
        onLineTap: (line) => tapped = line.index));
    final s = session(tester);
    controller.setPosition(const Duration(milliseconds: 2200));
    await tester.pump();
    expect(controller.activeLineIndex, 1);
    expect(s.visibleIndices, [0]);
    s.tapAt(s.cameraTextBounds(0).center);
    expect(tapped, 0);
    controller.setPosition(const Duration(milliseconds: 2750));
    await tester.pump();
    expect(s.layoutFor(0), isNull);
    expect(s.cameraFrame!.textOffscreen, isTrue);
    expect(_strokes(s), isNotEmpty);
    controller.load('[00:00]One\n[00:01]Two\n[00:12]');
    controller.setPosition(const Duration(seconds: 6));
    await tester.pump();
    expect(controller.activeLineIndex, 1);
    expect(s.cameraTextBounds(1).right, lessThanOrEqualTo(0));
    controller.setPosition(const Duration(milliseconds: 12000));
    await tester.pump();
    expect(s.layoutFor(1), isNull);
    expect(s.cameraFrame!.textOffscreen, isTrue);

    // A custom document can preserve whitespace and give the silent row
    // a nonzero text width. It has no plane during the previous row's exit.
    controller.loadDocument(LyricDocument(lines: [
      LyricLine(start: Duration.zero, text: 'Here'),
      LyricLine(start: const Duration(seconds: 2), text: '   '),
    ]));
    controller.setPosition(const Duration(milliseconds: 2200));
    await tester.pump();
    expect(s.activeIndex, 1);
    expect(s.visibleIndices, [0]);
    expect(s.lineRect(1), Rect.zero);
    expect(s.contentRect(1), Rect.zero);
    expect(s.lineProjection(1, s.baseRect(1)), isNull);
    tapped = null;
    s.tapAt(s.cameraTextBounds(0).center);
    expect(tapped, 0);
  });

  for (final reduced in [false, true]) {
    testWidgets(
        'hidden outro translations preserve the final word (reduced $reduced)',
        (tester) async {
      final controller = LyricController()
        ..load('[00:00]Solo<00:10>\n[00:04]', translation: '[00:04]Caption')
        ..setPosition(const Duration(seconds: 6));
      addTearDown(controller.dispose);
      final semantics = tester.ensureSemantics();
      final taps = <int>[];
      Future<void> show(bool translate) => tester.pumpWidget(MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: host(controller,
              preset: spatial.copyWith(
                  text: spatial.text.copyWith(showTranslation: translate),
                  interaction: spatial.interaction.copyWith(interactive: true)),
              onLineTap: (line) => taps.add(line.index))));
      String label() =>
          tester.semantics.find(find.byType(LyricViewport)).label.trim();

      await show(true);
      final s = session(tester);
      expect(label(), 'Caption');
      await show(false);
      expect(controller.activeLineIndex, 1);
      expect(label(), 'Solo');
      final point = s.cameraTextBounds(0).center;
      s.tapAt(point);
      expect(taps, [0]);

      // At nine seconds the untimed caption has left but the word is still sung.
      controller.setPosition(const Duration(seconds: 9));
      await tester.pump();
      expect(label(), 'Solo');
      await show(true);
      expect(label(), isEmpty);
      await show(false);
      expect(s.paintRows.single.index, 0);
      controller.setPosition(const Duration(seconds: 10));
      await tester.pump();
      expect(label(), reduced ? '' : 'Solo');
      if (!reduced) {
        controller.setPosition(const Duration(milliseconds: 10750));
        await tester.pump();
        expect(label(), isEmpty);
      }
      s.tapAt(point);
      expect(taps, [0]);
      semantics.dispose();
    });
  }

  testWidgets('spatial semantics follow the preview, final word and departure',
      (tester) async {
    final controller = LyricController()..load('[6000,1000]Here(6000,3000)');
    addTearDown(controller.dispose);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(host(controller, preset: spatial));
    final s = session(tester);
    Future<String> label(int ms) async {
      controller.setPosition(Duration(milliseconds: ms));
      await tester.pump();
      return tester.semantics.find(find.byType(LyricViewport)).label;
    }

    expect(await label(5000), 'Here');
    expect(s.hasCountdown, isTrue);
    expect(await label(8000), 'Here');
    expect(s.cameraFrame!.textOffscreen, isFalse);
    expect(await label(9750), isEmpty);
    expect(s.cameraFrame!.textOffscreen, isTrue);
    expect(await label(8000), 'Here');
    controller.load('[00:00]Last\n[00:02]');
    expect(await label(2200), 'Last');
    expect(controller.activeLineIndex, 1);
    expect(await label(2750), isEmpty);
    semantics.dispose();
  });

  testWidgets('spatial gives the last open word its own reading interval',
      (tester) async {
    final document = TtmlParser().parse('<p begin="0s">'
        '<span begin="0s" end="1s">A</span><span begin="5s">B</span></p>');
    final controller = LyricController(document: document);
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: spatial));
    final s = session(tester);
    Future<void> seek(int ms) async {
      controller.setPosition(Duration(milliseconds: ms));
      await tester.pump();
    }

    // The last word starts after the four seconds used for plain LRC.
    for (final ms in [2000, 5000, 9000]) {
      await seek(ms);
      expect(s.paintRows.single.index, 0);
    }
    await seek(9750);
    expect(s.paintRows, isEmpty);
    await seek(5000);
    expect(s.paintRows.single.index, 0);

    controller.loadDocument(document.copyWith(lines: [
      ...document.lines,
      LyricLine(start: const Duration(seconds: 6), text: ''),
    ]));
    await seek(6000);
    expect(s.paintRows.single.index, 0);
    await seek(6750);
    expect(s.cameraFrame!.textOffscreen, isTrue);
  });

  testWidgets('simulated words finish when the spatial outro starts',
      (tester) async {
    final controller = LyricController()
      ..load('[00:00]First\n[00:06]Last\n[00:26]')
      ..setPosition(const Duration(milliseconds: 5900));
    addTearDown(controller.dispose);
    final simulated = spatial.copyWith(
        motion: spatial.motion.copyWith(
            wordEffects: const LyricWordEffects(simulateTiming: true)));
    Future<void> show(LyricPreset preset) =>
        tester.pumpWidget(host(controller, preset: preset));
    await show(simulated);
    final state = session(tester);
    Duration end(int index) =>
        state.layoutFor(index)!.wordLine(index, true).segments.last.end;

    // The camera lays out the incoming lyric before its timestamp.
    expect(end(0), const Duration(seconds: 6));
    expect(end(1), const Duration(seconds: 10));
    controller.setPosition(const Duration(seconds: 10));
    await tester.pump();
    expect(state.paintRows.single.index, 1);
    final words = state.layout!.wordLine(1, true).segments;
    expect(words.last.progress(state.positionFor(1)), 1);
    expect(controller.document!.lines[1].end, isNull);

    // Reusing the same paragraph must not reuse an obsolete simulated end.
    await show(simulated.copyWith(holdLastLine: true));
    expect(end(1), const Duration(seconds: 26));
    await show(simulated);
    expect(end(1), const Duration(seconds: 10));
    await show(simulated.copyWith(
        effects: simulated.effects.copyWith(camera: const LyricCamera.none())));
    expect(end(1), const Duration(seconds: 26));
  });

  testWidgets('spatial simulation respects shorter gaps and source timing',
      (tester) async {
    final controller = LyricController()..load('[00:00]Last\n[00:02]');
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller,
        preset: spatial.copyWith(
            motion: spatial.motion.copyWith(
                wordEffects: const LyricWordEffects(simulateTiming: true)))));
    final state = session(tester);
    expect(state.layout!.wordLine(0, true).segments.last.end,
        const Duration(seconds: 2));
    controller.load('[00:00]Last');
    await tester.pump();
    expect(state.layout!.wordLine(0, true).segments, isEmpty);
    controller.load('[0,2000]Here(0,6000)\n[20000,0](20000,0)');
    await tester.pump();
    final words = state.layout!.wordLine(0, true).segments;
    expect(words.single.end, const Duration(seconds: 6));
  });

  testWidgets('holding the final lyric skips only the camera exit',
      (tester) async {
    final controller = LyricController()
      ..load('[00:00]Here\n[00:03]There\n[00:05]')
      ..setPosition(const Duration(milliseconds: 3200));
    addTearDown(controller.dispose);
    final held = spatial.copyWith(
      interaction: spatial.interaction.copyWith(interactive: true),
      holdLastLine: true,
    );
    int? tapped;
    Future<void> show(LyricPreset preset) => tester.pumpWidget(host(controller,
        preset: preset, onLineTap: (line) => tapped = line.index));
    await show(spatial);
    final s = session(tester);
    final entering = s.cameraTextBounds(1);
    await show(held);
    expect(s.cameraTextBounds(1), entering);
    controller.setPosition(const Duration(seconds: 7));
    await tester.pump();
    expect(controller.activeLineIndex, 2);
    expect(s.visibleIndices, [1]);
    final bounds = s.cameraTextBounds(1);
    expect(bounds.intersect(Offset.zero & s.size), bounds);
    s.tapAt(bounds.center);
    expect(tapped, 1);
    final strokes = _strokes(s);
    controller.setPosition(const Duration(seconds: 10));
    await tester.pump();
    expect(_strokes(s), isNot(strokes));
    expect(s.cameraFrame!.textOffscreen, isFalse);
    await show(spatial);
    expect(s.cameraFrame!.textOffscreen, isTrue);
    await show(held);
    expect(s.paintRows.single.index, 1);
    controller.setPosition(const Duration(milliseconds: 3200));
    await tester.pump();
    expect(s.cameraTextBounds(1), entering);
  });

  testWidgets('blank timestamps cannot turn a held lyric into opening credits',
      (tester) async {
    final controller = LyricController()
      ..load('[00:00]Solo\n[00:00.10]\n[00:00.20]')
      ..setPosition(const Duration(seconds: 6));
    addTearDown(controller.dispose);
    await tester.pumpWidget(
        host(controller, preset: spatial.copyWith(holdLastLine: true)));
    final s = session(tester);
    expect(s.paintRows.single.index, 0);
    controller.load('[00:00]Here\n[00:10]Skipped\n[00:10]\n[00:15]');
    await tester.pump();
    expect(s.paintRows.single.index, 0);
    // With hold off, the original ten-second interval still applies.
    await tester.pumpWidget(host(controller, preset: spatial));
    expect(s.paintRows.single.index, 0);
  });

  testWidgets('same-style rebuild on a timestamp keeps both paragraphs',
      (tester) async {
    final controller = LyricController()
      ..load(lyrics)
      ..setPosition(const Duration(milliseconds: 2800));
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: spatial));
    final s = session(tester);
    final first = s.layoutFor(0);
    final second = s.layoutFor(1);
    expect(first, isNotNull);
    expect(second, isNotNull);
    controller.setPosition(const Duration(seconds: 3));
    await tester.pumpWidget(host(controller, preset: spatial.copyWith()));
    expect(s.layoutFor(0), same(first));
    expect(s.layoutFor(1), same(second));
    await tester.pumpWidget(host(controller,
        preset: spatial.copyWith(
            text: spatial.text.copyWith(
                activeTextStyle:
                    spatial.text.activeTextStyle.copyWith(fontSize: 24)))));
    expect(s.layoutFor(0), isNot(same(first)));
    expect(s.layoutFor(1), isNot(same(second)));
  });

  testWidgets('spatial turns measure only the painted text and translation',
      (tester) async {
    final controller = LyricController(
        document: LyricDocument(lines: [
          for (var i = 0; i < 2; i++)
            LyricLine(
                start: Duration(seconds: 3 * i),
                text: 'one two three',
                translation: 'Translation $i',
                words: [
                  for (var j = 0; j < 3; j++)
                    LyricWord(
                        text: const ['one', 'two', 'three'][j],
                        start: Duration(seconds: 3 * i + j),
                        end: Duration(seconds: 3 * i + j + 1)),
                ]),
        ]),
        initialPosition: const Duration(milliseconds: 2900));
    addTearDown(controller.dispose);
    Future<void> show(LyricPreset preset) => tester.pumpWidget(
        host(controller, preset: preset, size: const Size(300, 400)));

    // The blur layer uses the normal font for padding. Its separate active
    // paragraphs provide a reference for wrapping and timed word gaps.
    await show(spatial.copyWith(
        effects: spatial.effects
            .copyWith(distanceBlur: const LyricDistanceBlur(maxSigma: 2))));
    final s = session(tester);
    final width = s.highlightWidth;
    final bounds = [s.cameraTextBounds(0), s.cameraTextBounds(1)];
    await show(spatial);
    expect(s.highlightWidth, width);
    expect([s.cameraTextBounds(0), s.cameraTextBounds(1)], bounds);
    final current = s.layoutFor(0)!.metric(0);
    final peer = s.layoutFor(1)!.metric(1);
    for (final row in [current, peer]) {
      expect(row.activeTextPainter, same(row.textPainter));
      expect(
          row.activeTranslationTextPainter, same(row.translationTextPainter));
      expect(row.debugPainterCount, lessThanOrEqualTo(3)); // Includes the mask.
    }
    const color = Color(0xFF12ABCD);
    final tinted = spatial.copyWith(
        text: spatial.text.copyWith(
      activeTextStyle: spatial.text.activeTextStyle.copyWith(color: color),
      activeTranslationTextStyle: const TextStyle(color: color),
    ));
    await show(tinted);
    expect(s.layoutFor(0)!.metric(0), same(current));
    expect(current.activeTextPainter.text!.style!.color, color);
    expect(current.activeTranslationTextPainter.text!.style!.color, color);
    expect(s.highlightWidth, width);
    await show(tinted.copyWith(
        effects: tinted.effects.copyWith(camera: const LyricCamera.none())));
    final normal = s.layoutFor(0)!.metric(0);
    expect(normal.textPainter, isNot(same(normal.activeTextPainter)));
    expect(normal.textPainter.text!.style!.fontSize,
        spatial.text.textStyle.fontSize);
  });

  testWidgets('pause holds the line entrance and resume finishes it in place',
      (tester) async {
    final source = _Player();
    addTearDown(source.events.close);
    final controller = LyricController(progressSource: source)..load(lyrics);
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: spatial));
    final s = session(tester);
    _RecordingCanvas paint() {
      final canvas = _RecordingCanvas();
      s.paintCameraLines(canvas, s.size);
      return canvas;
    }

    expect(paint().lines, isEmpty);
    source.position = const Duration(seconds: 1);
    source.play(false);
    await tester.pump();
    expect(paint().lights, isEmpty);
    expect(paint().lines, isEmpty, reason: 'Seeking before the first play');
    final bounds = s.cameraTextBounds(0);
    final layout = s.layout;
    source.play(true);
    await tester.pump();
    expect(paint().lines, isEmpty);
    await tester.pump(const Duration(milliseconds: 280));
    final entering = paint();
    source.play(false);
    await tester.pump(const Duration(seconds: 1));
    expect(paint().lines, entering.lines);
    expect(paint().lights, entering.lights);
    expect(tester.binding.transientCallbackCount, 0);
    source.play(true);
    await tester.pump();
    expect(paint().lines, entering.lines);
    await tester.pump(const Duration(milliseconds: 420));
    final visible = paint();
    double length(_RecordingCanvas c) => (c.lines[1] - c.lines[0]).distance;
    expect(length(entering), inExclusiveRange(0, length(visible)));
    expect(channel(entering.lights.last, 'a'),
        inExclusiveRange(0, channel(visible.lights.last, 'a')));
    expect(visible.lines, hasLength(6));
    source.play(false);
    await tester.pump(const Duration(seconds: 1));
    expect(paint().lines, visible.lines);
    expect(paint().lights, visible.lights);
    expect(s.cameraTextBounds(0), bounds);
    expect(s.layout, same(layout));
    expect(tester.binding.transientCallbackCount, 0);
    source.position = const Duration(seconds: 2);
    source.play(false);
    await tester.pump();
    expect(paint().lines, isNotEmpty);
    expect(paint().lines, isNot(visible.lines));
    source.position = const Duration(seconds: 1);
    source.play(false);
    await tester.pump();
    expect(paint().lines, visible.lines);
    controller.progressSource = null;
    await tester.pump();
    expect(paint().lines, visible.lines);
    controller.progressSource = source;
    await tester.pump();
    expect(paint().lines, isEmpty);
  });

  testWidgets('the opening fits the time before a long interlude preview',
      (tester) async {
    final controller = LyricController()
      ..load('[0,100]Oh(0,200)\n[10800,1000]Next(10800,1000)');
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: spatial));
    final s = session(tester);
    expect(s.cameraFrame!.entrance, 0);
    // The word outlasts the 100ms header and owns the full 200ms.
    controller.setPosition(const Duration(milliseconds: 67));
    await tester.pump();
    expect(s.cameraFrame!.entrance, 1);
    expect(s.paintRows.single.index, 0);
    controller.setPosition(const Duration(milliseconds: 199));
    await tester.pump();
    expect(s.paintRows.single.index, 0);
    expect(s.hasCountdown, isFalse);
    controller.setPosition(const Duration(milliseconds: 200));
    await tester.pump();
    expect(s.countdownNextIndex, 1);
    expect(s.countdownFrame, isNull);
    expect(s.cameraFrame!.first, 1);
    expect(s.paintRows.single.visual.activity, 0);
  });

  testWidgets('a short cue before a countdown skips the camera turn',
      (tester) async {
    final controller = LyricController()
      ..load('[0,2000]One(0,2000)\n[2000,200]Oh(2000,200)\n'
          '[6800,1000]Next(6800,1000)');
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: spatial));
    final s = session(tester);
    Future<void> seek(int ms) async {
      controller.setPosition(Duration(milliseconds: ms));
      await tester.pump();
    }

    await seek(1999);
    expect(s.visibleIndices, [0]);
    await seek(2000);
    expect(s.visibleIndices, [1]);
    await seek(2200);
    expect(s.countdownNextIndex, 2);

    // Disabling the entire countdown also removes its preview.
    await tester.pumpWidget(host(controller,
        preset: spatial.copyWith(countdown: const LyricCountdown.none())));
    await seek(2000);
    expect(s.visibleIndices, [1, 0]);
  });

  testWidgets('spatial previews reserve space for dots only after playback',
      (tester) async {
    final source = _Player();
    addTearDown(source.events.close);
    final controller = LyricController(progressSource: source)
      ..load('[00:06]Here\n[00:08]\n[00:14]There');
    addTearDown(controller.dispose);
    final preset = spatialDots.copyWith(
        effects: spatial.effects.copyWith(
            camera: const LyricCamera.spatial(showLineLights: false)));
    Future<void> show(LyricPreset style) => tester.pumpWidget(
        host(controller, preset: style, size: const Size(320, 100)));
    await show(preset);
    final s = session(tester);
    void preview(int index, {required bool dots}) {
      expect(s.cameraFrame!.first, index);
      expect(s.paintRows.single.visual.activity, 0);
      expect(_dots(s), hasLength(dots ? 3 : 0));
    }

    preview(0, dots: false);
    source.position = const Duration(seconds: 10);
    source.play(false);
    await tester.pump();
    preview(2, dots: false);
    final layout = s.layout;
    final fullHeight = s.cameraTextBounds(2).height;
    source.play(true);
    await tester.pump();
    preview(2, dots: true);
    expect(s.layout, same(layout));
    expect(s.cameraTextBounds(2).height, lessThan(fullHeight));
    source.play(false);
    await tester.pump();
    preview(2, dots: true);
    source.position = Duration.zero;
    source.play(false);
    await tester.pump();
    preview(0, dots: true);

    // Recreating the camera keeps the current song's playback history.
    await show(LyricPresets.cinema);
    await show(preset);
    preview(0, dots: true);
    controller.load('[00:06]Replacement');
    await tester.pump();
    preview(0, dots: false);
  });

  testWidgets('spatial dots share the next lyric and lines through each gap',
      (tester) async {
    final controller = LyricController()
      ..load('[00:06]Here\n[00:08]\n[00:14]There');
    addTearDown(controller.dispose);
    final taps = <int>[];
    await tester.pumpWidget(host(controller,
        preset: spatialDots.copyWith(
          interaction: spatial.interaction.copyWith(interactive: true),
          effects: spatial.effects.copyWith(
              camera: const LyricCamera.spatial(showLineLights: false)),
        ),
        onLineTap: (details) => taps.add(details.index)));
    final s = session(tester);
    Future<List<PaintedDot>> sample(int ms) async {
      controller.setPosition(Duration(milliseconds: ms));
      await tester.pump();
      final next = s.countdownNextIndex!;
      expect(s.activeIndex, -1);
      expect(s.visibleIndices, [next]);
      expect(s.cameraFrame!.first, next);
      expect(s.paintRows.single.visual.activity, 0);
      expect(_strokes(s), isNotEmpty);
      final dots = _dots(s);
      expect(dots, hasLength(3));
      expect(dots[1].center.dy, lessThan(s.cameraTextBounds(next).top));
      return dots;
    }

    for (final start in [6000, 14000]) {
      await sample(start - 5600);
      final full = await sample(start - 3000);
      final half = await sample(start - 1500);
      final next = s.countdownNextIndex!;
      final layout = s.layout;
      s.tapAt(half[1].center);
      s.tapAt(s.cameraTextBounds(next).center);
      expect(taps, [next]);
      taps.clear();
      expect(half[1].center, isNot(full[1].center));
      expect(half[1].radius, isNot(full[1].radius));
      expect(half.first.center.dx, greaterThan(half.last.center.dx));
      expect(channel(half.first.color, 'a'), closeTo(.2, .005));
      expect(channel(half[1].color, 'a'), closeTo(.6, .005));
      expect(half.last.color, colorCloseTo(spatial.countdown.color!));
      final canvas = _RecordingCanvas();
      s.painter!.paint(canvas, s.size);
      expect(canvas.glows, hasLength(2));
      expect(channel(canvas.glows.first, 'a'), closeTo(.5, .005));
      expect(channel(canvas.glows.last, 'a'), 1);
      await tester.pump(const Duration(seconds: 1));
      expect(_dots(s)[1].center, half[1].center);
      expect(tester.binding.transientCallbackCount, 0);

      final leaving = await sample(start - 10);
      for (final dot in leaving) {
        expect(channel(dot.color, 'a'), lessThan(.03));
      }
      final before = s.cameraTextBounds(next);
      controller.setPosition(Duration(milliseconds: start));
      await tester.pump();
      expect(s.hasCountdown, isFalse);
      expect(s.layout, same(layout));
      expect(s.activeIndex, next);
      expect(s.activity(next), 1);
      expect(_dots(s), isEmpty);
      expect((s.cameraTextBounds(next).center - before.center).distance,
          lessThan(1));
      controller.timeOffset = const Duration(milliseconds: -1500);
      await tester.pump();
      final replay = _dots(s);
      expect(replay[1].center, half[1].center);
      expect(replay[1].radius, half[1].radius);
      expect(replay[1].color, half[1].color);
      controller.timeOffset = Duration.zero;
    }
  });

  testWidgets(
      'the preview uses the same wrapped lyric and translation as playback',
      (tester) async {
    const start = Duration(seconds: 6);
    final controller = LyricController(
        document: LyricDocument(lines: [
          LyricLine(start: start, text: 'Skipped'),
          LyricLine(
              start: start, text: 'First\nSecond', translation: 'Caption'),
        ]),
        initialPosition: const Duration(seconds: 5));
    addTearDown(controller.dispose);
    final preset = spatialDots.copyWith(
      effects: spatial.effects.copyWith(
        distanceBlur: const LyricDistanceBlur(maxSigma: 3),
        camera: const LyricCamera.spatial(showLines: false),
      ),
      layout: spatial.layout.copyWith(
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16)),
    );
    Future<void> show(LyricPreset style) => tester.pumpWidget(
        host(controller, preset: style, size: const Size(320, 176)));
    await show(LyricPresets.cinema);
    final s = session(tester);
    expect(s.visibleIndices, [1]);
    expect(s.cameraFrame, isNull);
    expect(s.countdownFrame, isNull);
    await show(preset);
    expect(controller.activeLineIndex, isNull);
    expect(s.visibleIndices, [1]);
    expect(s.blurFor(1), 0);
    expect(s.layout!.metric(1).hasTranslation, isTrue);
    final preview = s.cameraTextBounds(1);
    final dots = _dots(s);
    expect(dots[1].center.dy, inInclusiveRange(28, preview.top));
    expect(preview.bottom, lessThanOrEqualTo(148));
    expect(_strokes(s), isEmpty);
    controller.setPosition(start - const Duration(microseconds: 1));
    await tester.pump();
    final atCue = s.cameraTextBounds(1);
    controller.setPosition(start);
    await tester.pump();
    expect(controller.activeLineIndex, 1);
    expect(s.cameraTextBounds(1).height, closeTo(atCue.height, .01));
    expect(s.activity(1), 1);
    expect(s.blurFor(1), 0);
  });

  testWidgets('spatial dots respect padding, direction and motion settings',
      (tester) async {
    final controller = LyricController()
      ..load('[00:06]Here')
      ..setPosition(const Duration(milliseconds: 4500));
    addTearDown(controller.dispose);
    const padding = EdgeInsets.fromLTRB(20, 52, 16, 60);
    final preset = spatialDots.copyWith(
      layout: spatial.layout.copyWith(
        contentAlignment: LyricContentAlignment.start,
        padding: padding,
      ),
      effects: spatial.effects
          .copyWith(camera: const LyricCamera.spatial(showLines: false)),
    );
    Future<List<PaintedDot>> show(
        {bool reduced = false,
        bool enabled = true,
        Size size = const Size(400, 240)}) async {
      await tester.pumpWidget(TickerMode(
          enabled: enabled,
          child: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: host(controller,
                  preset: preset, size: size, direction: TextDirection.rtl))));
      return _dots(session(tester));
    }

    final moving = await show();
    expect(moving.first.center.dx, greaterThan(300));
    expect(moving.first.center.dx, greaterThan(moving.last.center.dx));
    expect(channel(moving.first.color, 'a'), closeTo(.2, .005));
    for (final dots in [
      await show(reduced: true),
      await show(enabled: false)
    ]) {
      expect(dots.first.center, const Offset(381, 76));
      expect(dots.first.radius, 3);
      expect(dots.first.center, isNot(moving.first.center));
      expect(dots.first.color, moving.first.color);
    }
    const small = Size(68, 116);
    final reading = padding.deflateRect(Offset.zero & small);
    for (final reduced in [false, true]) {
      final dots = await show(size: small, reduced: reduced);
      expect(dots, hasLength(3));
      for (final dot in dots) {
        final bounds = Rect.fromCircle(center: dot.center, radius: dot.radius);
        expect(bounds.intersect(reading.inflate(.001)), bounds);
      }
    }
  });

  testWidgets('lines open during countdown and stay open at the lyric cue',
      (tester) async {
    final source = _Player()
      ..position = const Duration(milliseconds: 5900)
      ..isAdvancing = true;
    addTearDown(source.events.close);
    final controller = LyricController(progressSource: source)
      ..load('[00:06]Here\n[00:09]There');
    addTearDown(controller.dispose);
    Future<void> show(bool lines) => tester.pumpWidget(host(controller,
        preset: spatial.copyWith(
            effects: spatial.effects.copyWith(
                camera: spatial.effects.camera.copyWith(showLines: lines)))));
    await show(true);
    final s = session(tester);
    expect(s.hasCountdown, isTrue);
    await tester.pump(const Duration(seconds: 1));
    expect(_strokes(s), isNotEmpty);
    source.position = const Duration(seconds: 6);
    await tester.pump();
    expect(s.hasCountdown, isFalse);
    final atCue = _strokes(s);
    expect(atCue, isNotEmpty);
    await tester.pump(const Duration(milliseconds: 700));
    final full = _strokes(s);
    expect(full, atCue);
    await show(false);
    await tester.pump(const Duration(milliseconds: 250));
    expect(_strokes(s), isNotEmpty);
    expect(_strokes(s), isNot(full));
    await show(true);
    await tester.pump(const Duration(milliseconds: 500));
    expect(_strokes(s), full);
    source.play(false);
    await show(false);
    await tester.pump(const Duration(milliseconds: 500));
    expect(_strokes(s), isEmpty);
    await show(true);
    expect(_strokes(s), full, reason: 'An explicit toggle works while paused');
    controller.load('[00:00]Other track');
    await tester.pump();
    expect(_strokes(s), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('line styling changes strokes and lights without moving lyrics',
      (tester) async {
    final controller = LyricController()
      ..load(lyrics)
      ..setPosition(const Duration(milliseconds: 1500));
    addTearDown(controller.dispose);
    Future<_RecordingCanvas> paint(LyricCamera camera) async {
      await tester.pumpWidget(host(controller,
          preset: spatial.copyWith(
              effects: spatial.effects.copyWith(camera: camera))));
      final s = session(tester);
      final canvas = _RecordingCanvas();
      s.painter!.paint(canvas, s.size);
      return canvas;
    }

    final original = await paint(spatial.effects.camera);
    final bounds = session(tester).cameraTextBounds(0);
    expect(original.lights.last,
        colorCloseTo(spatial.text.activeTextStyle.color!));
    const color = Color(0x80FF8800);
    final camera = spatial.effects.camera
        .copyWith(lineColor: color, lineWidthFactor: 1.5, lineOpacity: .5);
    final styled = await paint(camera);
    expect(styled.lines, original.lines);
    for (var i = 0; i < styled.widths.length; i++) {
      expect(styled.widths[i], closeTo(original.widths[i] * 1.5, .001));
    }
    expect(styled.colors.first, colorCloseTo(withAlphaValue(color, .25 * .46)));
    expect(styled.lights.last, colorCloseTo(withAlphaValue(color, .25)));
    final plain = await paint(camera.copyWith(showLineLights: false));
    expect(plain.colors, styled.colors);
    expect(plain.lights, isEmpty);
    final hidden = await paint(camera.copyWith(lineOpacity: 0));
    expect(hidden.lines, isEmpty);
    expect(hidden.lights, isEmpty);
    expect(session(tester).cameraTextBounds(0), bounds);
  });

  testWidgets('spatial text leaves the line background intact', (tester) async {
    final controller =
        LyricController(initialPosition: const Duration(seconds: 1))
          ..load(lyrics);
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: spatial));
    final s = session(tester);
    final canvas = _RecordingCanvas();
    s.painter!.paint(canvas, s.size);
    expect(canvas.lines, isNotEmpty);
    expect(canvas.clips, [Offset.zero & s.size]);
    expect(canvas.layers, 0);
    controller.setPosition(const Duration(seconds: 3));
    await tester.pump();
    s.painter!.paint(canvas, s.size);
    expect(canvas.layers, 0, reason: 'No opacity layers for plain lyrics');

    controller.loadDocument(lines(count: 4));
    controller.setPosition(const Duration(milliseconds: 1040));
    await tester.pump();
    final timed = _RecordingCanvas();
    expect(s.visibleIndices, [1, 0]);
    s.painter!.paint(timed, s.size);
    expect(timed.layers, 2, reason: 'Only the two timed word masks');
  });

  testWidgets('a single camera fills the scene outside the lyric viewport',
      (tester) async {
    final controller =
        LyricController(initialPosition: const Duration(milliseconds: 500))
          ..load(lyrics);
    addTearDown(controller.dispose);
    var builds = 0;
    int? tapped;
    Future<void> show({bool lines = true, bool reduced = false}) =>
        tester.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: LyricView(
              controller: controller,
              preset: spatial.copyWith(
                interaction: spatial.interaction.copyWith(interactive: true),
                effects: spatial.effects
                    .copyWith(camera: LyricCamera.spatial(showLines: lines)),
              ),
              onLineTap: (details) => tapped = details.index,
              sceneBuilder: (context, lyrics) {
                builds++;
                return Padding(
                    padding: const EdgeInsets.fromLTRB(60, 100, 120, 200),
                    child: lyrics);
              },
            ),
          ),
        ));

    await show();
    final s = session(tester);
    final scene = tester.getSize(find.byType(LyricView));
    expect(controller.attachedViewIds, hasLength(1));
    expect(s.size, Size(scene.width - 180, scene.height - 300));
    expect(_strokes(s), isEmpty, reason: 'No duplicate strokes inside lyrics');
    final background =
        find.byWidgetPredicate((w) => w is CustomPaint && w.painter != null);
    List<Offset> lines() {
      final canvas = _RecordingCanvas();
      final painter = tester.widget<CustomPaint>(background).painter!;
      painter.paint(canvas, tester.getSize(background));
      expect(canvas.clips, [Offset.zero & scene]);
      return canvas.lines;
    }

    final before = lines();
    expect(before, isNotEmpty);
    final initialBuilds = builds;
    controller.setPosition(const Duration(seconds: 1));
    await tester.pump();
    expect(lines(), isNot(before));
    expect(builds, initialBuilds);
    final viewport = tester.getRect(find.byType(LyricViewport));
    await tester.tapAt(const Offset(10, 10));
    expect(tapped, isNull);
    await tester.tapAt(viewport.topLeft + s.cameraTextBounds(0).center);
    expect(tapped, 0);
    await show(reduced: true);
    expect(lines(), isEmpty);
    await show(lines: false);
    expect(background, findsNothing);
    expect(session(tester).cameraFrame, isNotNull);
  });

  for (final (name, source) in [
    ('a leading blank', '[00:00]\n[00:00.05]Oh\n[00:00.25]Next'),
    ('a duplicate', '[00:00.05]Skipped\n[00:00.05]Oh\n[00:00.25]Next'),
    ('trailing blanks', '[00:00]Oh\n[00:00.20]\n[00:00.25]'),
    (
      'a blank after credits',
      '[00:00]A\n[00:00.04]B\n[00:00.08]Oh\n[00:00.20]'
    ),
  ]) {
    testWidgets('$name cannot turn a short opening lyric into credits',
        (tester) async {
      final controller = LyricController()
        ..load(source)
        ..setPosition(const Duration(milliseconds: 175));
      addTearDown(controller.dispose);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(host(controller, preset: spatial));
      expect(controller.activeLine!.text, 'Oh');
      expect(session(tester).paintRows.map((row) => row.index),
          [controller.activeLineIndex]);
      expect(tester.semantics.find(find.byType(LyricViewport)).label, 'Oh');
      semantics.dispose();
    });
  }

  testWidgets('hiding an opening translation restores the short lyric',
      (tester) async {
    final controller = LyricController()
      ..load('[00:00]\n[00:00.05]Oh\n[00:00.25]Next',
          translation: '[00:00]Credit')
      ..setPosition(const Duration(milliseconds: 175));
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: spatial));
    final s = session(tester);
    expect(s.cameraFrame!.textOffscreen, isTrue);
    await tester.pumpWidget(host(controller,
        preset: spatial.copyWith(
            text: spatial.text.copyWith(showTranslation: false))));
    expect(s.paintRows.single.index, 1);
  });

  testWidgets('credits a few frames apart keep one viewpoint', (tester) async {
    final controller = LyricController()
      ..load('[00:00]A\n[00:00.04]B\n[00:00.08]C\n[00:00.12]Song');
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: spatial));
    final s = session(tester);
    final start = _strokes(s);
    for (final ms in [39, 40, 60, 80, 119]) {
      controller.setPosition(Duration(milliseconds: ms));
      await tester.pump();
      expect(s.visibleIndices, [ms ~/ 40]);
      expect(_strokes(s), start);
      expect(s.cameraTextBounds(s.activeIndex).left,
          greaterThanOrEqualTo(s.size.width));
    }
  });

  testWidgets('a single lyric enters, exits and leaves a moving backdrop',
      (tester) async {
    final controller = LyricController()..load('[00:00]Solo');
    addTearDown(controller.dispose);
    final taps = <int>[];
    await tester.pumpWidget(host(controller,
        preset: spatial.copyWith(
            interaction: spatial.interaction.copyWith(interactive: true)),
        onLineTap: (line) => taps.add(line.index)));
    final s = session(tester);
    final screen = Offset.zero & s.size;
    Future<Rect> at(int ms) async {
      controller.setPosition(Duration(milliseconds: ms));
      await tester.pump();
      return s.cameraTextBounds(0);
    }

    final start = await at(0);
    expect(start.left, greaterThanOrEqualTo(screen.right));
    final entering = await at(50);
    expect(entering.overlaps(screen), isTrue);
    expect(entering.right, greaterThan(screen.right));
    final settled = await at(500);
    expect(settled.intersect(screen), settled);
    s.tapAt(settled.center);
    // Plain LRC has no final end. Keep the four-second reading interval.
    final held = await at(4000);
    expect(held.intersect(screen), held);
    final leaving = await at(4500);
    expect(leaving.left, lessThan(screen.left));
    expect(leaving.overlaps(screen), isTrue);
    await tester.pump(const Duration(seconds: 1));
    expect(s.cameraTextBounds(0), leaving, reason: 'Pause freezes the exit');
    expect((await at(4750)).right, lessThanOrEqualTo(screen.left));
    final canvas = _RecordingCanvas();
    final painter = s.painter!;
    painter.paint(canvas, s.size);
    expect(painter.debugPaintedLines, 0);
    s.tapAt(held.center);
    expect(taps, [0]);
    expect(canvas.lines, isNotEmpty);
    await at(7000);
    expect(_strokes(s), isNot(canvas.lines));
    expect(await at(4500), leaving);
    expect(await at(50), entering);
    expect(await at(0), start);
    expect(controller.activeLineIndex, 0);
  });

  testWidgets('character float sleeps after the outro and resumes on seek',
      (tester) async {
    final controller = LyricController()
      ..load('[00:00]Solo')
      ..setPosition(const Duration(seconds: 1));
    addTearDown(controller.dispose);
    final preset = spatial.copyWith(
      motion: spatial.motion.copyWith(
          wordEffects: const LyricWordEffects(
              floatAmplitude: 1, floatMode: LyricFloatMode.all)),
      effects: spatial.effects
          .copyWith(camera: const LyricCamera.spatial(showLines: false)),
    );
    await tester.pumpWidget(host(controller, preset: preset));
    final s = session(tester);
    expect(s.paintRows, hasLength(1));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    controller.setPosition(const Duration(seconds: 6));
    await tester.pump();
    expect(s.paintRows, isEmpty);
    expect(tester.binding.transientCallbackCount, 0);
    var repaints = 0;
    s.addListener(() => repaints++);
    await tester.pump(const Duration(seconds: 2));
    expect(repaints, 0);
    controller.setPosition(const Duration(seconds: 2));
    await tester.pump();
    expect(s.paintRows, hasLength(1));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('reduced motion fits large text and taps between the controls',
      (tester) async {
    final controller = LyricController(
        document: LyricDocument(lines: [
          LyricLine(
              start: Duration.zero,
              text: 'One\nTwo\nThree',
              translation: 'First\nSecond'),
        ]),
        initialPosition: const Duration(seconds: 1));
    addTearDown(controller.dispose);
    const size = Size(640, 320);
    const padding = EdgeInsets.fromLTRB(28, 60, 28, 98);
    final reading = padding.deflateRect(Offset.zero & size);
    final taps = <int>[];
    await tester.pumpWidget(MediaQuery(
        // ignore: deprecated_member_use
        data: const MediaQueryData(disableAnimations: true, textScaleFactor: 2),
        child: host(controller,
            size: size,
            preset: spatial.copyWith(
              layout: spatial.layout.copyWith(padding: padding),
              interaction: spatial.interaction.copyWith(interactive: true),
            ),
            onLineTap: (line) => taps.add(line.index))));
    final s = session(tester);
    expect(s.cameraFrame, isNull);
    expect(s.baseRect(0).height, greaterThan(reading.height));
    expect(s.paintRows.single.projection, isNotNull);
    final bounds = s.contentRect(0);
    expect(bounds.height, closeTo(reading.height, .001));
    expect(bounds.intersect(reading.inflate(.001)), bounds);
    expect(s.lineRect(0), bounds);
    s.tapAt(bounds.center);
    s.tapAt(bounds.bottomCenter + const Offset(0, 1));
    expect(taps, [0]);
    controller.setPosition(const Duration(seconds: 2));
    await tester.pump();
    expect(s.contentRect(0), bounds);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('vertical padding reserves reading space without clipping travel',
      (tester) async {
    final controller = LyricController()..load(lyrics);
    addTearDown(controller.dispose);
    const size = Size(320, 560);
    const padding = EdgeInsets.fromLTRB(28, 72, 28, 204);
    final screen = Offset.zero & size;
    final reading =
        Rect.fromLTRB(0, padding.top, size.width, size.height - padding.bottom);
    await tester.pumpWidget(host(controller,
        size: size,
        preset: spatial.copyWith(
            layout: spatial.layout.copyWith(padding: padding))));
    final s = session(tester);
    var crossedTop = false, crossedBottom = false;
    for (var ms = 2520; ms < 3500; ms += 20) {
      controller.setPosition(Duration(milliseconds: ms));
      await tester.pump();
      final active = s.cameraTextBounds(s.activeIndex);
      expect(active.intersect(reading), active, reason: '$ms ms');
      final peer = s.cameraTextBounds(1 - s.activeIndex);
      if (peer.overlaps(screen) && !peer.overlaps(reading)) {
        final painter = s.painter!;
        painter.paint(_RecordingCanvas(), size);
        expect(painter.debugPaintedLines, 2);
        if (peer.bottom <= reading.top) crossedTop = true;
        if (peer.top >= reading.bottom) crossedBottom = true;
      }
    }
    expect(crossedTop && crossedBottom, isTrue);
  });

  testWidgets('the camera can pull back and drift in either direction',
      (tester) async {
    final controller = LyricController(
        document: LyricDocument(
            lines: List.generate(
                14,
                (i) =>
                    LyricLine(start: Duration(seconds: 3 * i), text: 'Here'))));
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: spatial));
    final s = session(tester);
    Future<Rect> sample(int i, int ms) async {
      controller.setPosition(Duration(milliseconds: 3000 * i + ms));
      await tester.pump();
      return s.cameraTextBounds(i);
    }

    final sizes = <double>[], horizontal = <double>[], vertical = <double>[];
    for (var i = 0; i < 13; i++) {
      final start = await sample(i, 700);
      final end = await sample(i, 2400);
      sizes.add(end.width / start.width);
      horizontal.add(end.center.dx - start.center.dx);
      vertical.add(end.center.dy - start.center.dy);
    }
    expect(sizes, contains(lessThan(.95)));
    expect(sizes, contains(greaterThan(1.05)));
    for (final axis in [horizontal, vertical]) {
      expect(axis, contains(lessThan(-5)));
      expect(axis, contains(greaterThan(5)));
    }
    final first = await sample(0, 1500);
    final lines = _strokes(s);
    expect(await sample(6, 1500), isNot(first));
    expect(_strokes(s), isNot(lines));
    expect(await sample(0, 1500), first);
    expect(_strokes(s), lines);
  });

  testWidgets('fast syllables limit travel without restarting the orbit',
      (tester) async {
    final controller = LyricController()
      ..load('[00:00]A\n[00:03]A\n[00:03.40]A\n[00:04.50]A\n[00:04.70]A');
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: spatial));
    final s = session(tester);
    for (final ms in [3000, 3400, 4500, 4700]) {
      final boundary = Duration(milliseconds: ms);
      controller.setPosition(boundary - const Duration(microseconds: 1));
      await tester.pump();
      final outgoing = s.cameraTextBounds(s.activeIndex);
      controller.setPosition(boundary);
      await tester.pump();
      final incoming = s.cameraTextBounds(s.activeIndex);
      final distance = (outgoing.center - incoming.center).distance;
      if (ms < 4500) {
        expect(s.visibleIndices, hasLength(2));
        // Allow room for both syllables without a full camera swing.
        expect(outgoing.overlaps(incoming), isFalse);
        final gap = distance - (outgoing.height + incoming.height) / 2;
        expect(gap, lessThan(s.size.height * .1));
        expect(
            (s.cameraTextBounds(s.activeIndex - 1).center - outgoing.center)
                .distance,
            lessThan(.01));
      } else {
        expect(s.visibleIndices, hasLength(1));
        expect(distance, lessThan(.01));
        expect(incoming.width, closeTo(outgoing.width, .01));
      }
    }
  });

  testWidgets(
      'the active lyric fits while its neighbor crosses the viewport edge',
      (tester) async {
    final controller = LyricController(
        document: LyricDocument(lines: [
      for (final ms in [58000, 62411, 65099, 68100, 71500])
        LyricLine(
          start: Duration(milliseconds: ms),
          text: 'A long line that wraps across the viewport',
          translation: 'A second line underneath',
        ),
    ]));
    addTearDown(controller.dispose);
    for (final size in [const Size(390, 460), const Size(640, 175)]) {
      await tester.pumpWidget(host(controller, size: size, preset: spatial));
      final s = session(tester);
      for (final boundary in [62411, 65099, 68100]) {
        final viewport = Offset.zero & size;
        var entered = false, exited = false;
        for (var offset = -475; offset <= 475; offset += 25) {
          controller.setPosition(Duration(milliseconds: boundary + offset));
          await tester.pump();
          final active = s.cameraTextBounds(s.activeIndex);
          final other = s.visibleIndices.singleWhere((i) => i != s.activeIndex);
          final peer = s.cameraTextBounds(other);
          final reason = '${boundary + offset}ms in $size';
          expect(active.intersect(viewport), active, reason: reason);
          expect(peer.overlaps(active), isFalse, reason: reason);
          expect(s.visualState(other).opacity, 1);
          if (offset.abs() == 475) {
            expect(peer.overlaps(viewport), isFalse, reason: reason);
            final painter = s.painter!;
            painter.paint(_RecordingCanvas(), size);
            expect(painter.debugPaintedLines, 1, reason: reason);
          } else if (offset == 0) {
            expect(peer.intersect(viewport), peer, reason: reason);
          } else if (peer.overlaps(viewport) &&
              peer.intersect(viewport) != peer) {
            if (offset < 0) {
              entered = true;
            } else {
              exited = true;
            }
          }
        }
        expect(entered && exited, isTrue, reason: 'Turn at $boundary in $size');
      }
    }
  });

  testWidgets('taps follow only the visible text through a sideways turn',
      (tester) async {
    final controller = LyricController()
      ..load('[00:21]Here\n[00:24.12]There\n[00:27]Beyond');
    addTearDown(controller.dispose);
    final taps = <int>[];
    const size = Size(640, 240);
    final viewport = Offset.zero & size;
    await tester.pumpWidget(host(controller,
        size: size,
        preset: spatial.copyWith(
            interaction: spatial.interaction.copyWith(interactive: true)),
        onLineTap: (details) => taps.add(details.index)));
    final s = session(tester);
    for (var ms = 24120; ms < 24620; ms += 20) {
      controller.setPosition(Duration(milliseconds: ms));
      await tester.pump();
      final old = s.cameraTextBounds(0);
      if (old.center.dx < size.width || old.left >= size.width) continue;
      final current = s.cameraTextBounds(1);
      s.tapAt(old.intersect(viewport).center);
      s.tapAt(old.center);
      s.tapAt(Offset((old.left + current.right) / 2, old.center.dy));
      s.tapAt(current.center);
      break;
    }
    expect(taps, [0, 1]);
  });

  testWidgets(
      'plain LRC drives camera paint without relayout or a second clock',
      (tester) async {
    final controller = LyricController()..load(lyrics);
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: spatial));
    final s = session(tester);
    final layout = s.layout;
    final start = s.contentRect(0);
    final startLines = _strokes(s);
    expect(startLines, isEmpty, reason: 'No lines before manual playback');
    var repaints = 0;
    s.addListener(() => repaints++);
    controller.setPosition(const Duration(seconds: 2));
    await tester.pump();
    expect(repaints, greaterThan(0));
    expect(s.layout, same(layout));
    final end = s.contentRect(0);
    expect(end.width, greaterThan(start.width));
    expect(end.center, isNot(start.center));
    expect(_strokes(s), isNotEmpty);
    await tester.pump(const Duration(seconds: 1));
    expect(s.contentRect(0), end);
    expect(tester.binding.transientCallbackCount, 0);

    await tester.pumpWidget(host(controller,
        preset: spatial.copyWith(
            effects: spatial.effects.copyWith(
                camera: const LyricCamera.spatial(showLines: false)))));
    expect(_strokes(s), isEmpty);
    expect(s.contentRect(0), end);
    controller.setPosition(Duration.zero);
    await tester.pump();
    expect(s.contentRect(0), start);
    expect(_strokes(s), isEmpty);
  });

  testWidgets(
      'both planes share a continuous camera across timestamps and seeks',
      (tester) async {
    final controller = LyricController()..load(lyrics);
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: spatial));
    final s = session(tester);
    controller.setPosition(const Duration(microseconds: 2999999));
    await tester.pump();
    expect(s.visibleIndices, [1, 0]);
    final incoming = s.contentRect(1);
    final outgoing = s.contentRect(0);
    final oldLayout = s.layoutFor(0);
    final newLayout = s.layoutFor(1);
    expect(s.visualState(1).opacity, 1);
    expect(s.visualState(0).opacity, 1);
    controller.setPosition(const Duration(seconds: 3));
    await tester.pump();
    expect(s.activeIndex, 1);
    expect(s.layoutFor(0), same(oldLayout));
    expect(s.layoutFor(1), same(newLayout));
    expect(s.visibleIndices, [1, 0]);
    expect((s.contentRect(1).center - incoming.center).distance, lessThan(.02));
    expect((s.contentRect(0).center - outgoing.center).distance, lessThan(.02));
    final linesAtBoundary = _strokes(s);
    controller.setPosition(const Duration(seconds: 7));
    await tester.pump();
    expect(s.visibleIndices, [2]);
    expect(s.layoutFor(0), isNull);
    expect(s.layoutFor(1), isNull);
    controller.timeOffset = const Duration(seconds: -4);
    await tester.pump();
    expect(_strokes(s), linesAtBoundary);
    controller.load('[00:00]Replacement');
    await tester.pump();
    expect(s.visibleIndices, [0]);
    expect(s.layoutFor(1), isNull);
    controller.clear();
    await tester.pump();
    expect(s.painter, isNull);
    expect(s.cameraFrame, isNull);
  });

  testWidgets('countdowns preview the next cue after motion is reenabled',
      (tester) async {
    final controller = LyricController()..load(lyrics);
    addTearDown(controller.dispose);
    controller.setPosition(const Duration(seconds: 3));
    Future<void> show({bool reduced = false, bool enabled = true}) async {
      await tester.pumpWidget(TickerMode(
          enabled: enabled,
          child: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: host(controller, preset: spatial))));
    }

    await show();
    final s = session(tester);
    expect(s.visibleIndices, [1, 0]);
    await show(reduced: true);
    expect(s.visibleIndices, [1]);
    expect(_strokes(s), isEmpty);
    expect(s.lineRect(1), s.flatLineRect(1));
    await show(enabled: false);
    expect(s.cameraFrame, isNull);
    await show();
    expect(_strokes(s), isNotEmpty);
    controller.load('[0,1000]A(0,1000)\n[6000,1000]B(6000,1000)');
    controller.setPosition(const Duration(milliseconds: 5900));
    await tester.pump();
    expect(s.hasCountdown, isTrue);
    expect(s.cameraFrame!.first, 1);
    expect(s.visibleIndices, [1]);
    expect(s.activity(1), 0);
    expect(_strokes(s), isNotEmpty);
    controller.setPosition(const Duration(seconds: 6));
    await tester.pump();
    expect(s.visibleIndices, [1]);
    expect(s.visualState(1).opacity, 1);
  });

  testWidgets('switching to a scrolling countdown drops the adjacent paragraph',
      (tester) async {
    final controller = LyricController()
      ..load('[0,1000]A(0,1000)\n[6000,1000]B(6000,1000)')
      ..setPosition(const Duration(milliseconds: 5900));
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller,
        preset: spatial.copyWith(countdown: const LyricCountdown.none())));
    expect(session(tester).visibleIndices, [1, 0]);
    await tester.pumpWidget(host(controller, preset: const LyricPreset()));
    await tester.pumpAndSettle();
    expect(session(tester).hasCountdown, isTrue);
    expect(session(tester).cameraFrame, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('spatial turns include a visible translation-only cue',
      (tester) async {
    final controller = LyricController()
      ..load('[00:00]One\n[00:02]\n[00:04]End', translation: '[00:02]Two');
    addTearDown(controller.dispose);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(host(controller, preset: spatial));
    final s = session(tester);
    Future<String> seek(int seconds) async {
      controller.setPosition(Duration(seconds: seconds));
      await tester.pump();
      return tester.semantics.find(find.byType(LyricViewport)).label.trim();
    }

    expect(await seek(2), 'Two');
    expect(s.paintRows.map((row) => row.index), [1, 0]);
    expect(await seek(4), 'End');
    expect(s.paintRows.map((row) => row.index), [2, 1]);

    await tester.pumpWidget(host(controller,
        preset: spatial.copyWith(
            text: spatial.text.copyWith(showTranslation: false))));
    expect(await seek(2), isEmpty);
    expect(s.cameraFrame!.second, isNull);
    await seek(4);
    expect(s.cameraFrame!.textOffscreen, isTrue);
    semantics.dispose();
  });

  testWidgets('a brief translation cuts directly to the next lyric',
      (tester) async {
    final controller = LyricController()
      ..load('[00:01.80]\n[00:02]End', translation: '[00:01.80]Two')
      ..setPosition(const Duration(seconds: 2));
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: spatial));
    // 200 ms is too short for a turn, but the preceding cue was visible.
    expect(session(tester).paintRows.single.index, 1);
  });

  testWidgets('a skipped blank keeps the lyric visible on a paused seek',
      (tester) async {
    final controller = LyricController()
      ..load('[00:00]A\n[00:02]\n[00:02]B\n[00:04]C');
    addTearDown(controller.dispose);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(host(controller, preset: spatial));
    controller.setPosition(const Duration(seconds: 2));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(controller.activeLineIndex, 2);
    expect(session(tester).paintRows.map((row) => row.index), [2]);
    expect(tester.semantics.find(find.byType(LyricViewport)).label, 'B');
    semantics.dispose();
  });

  testWidgets('skipped lyrics preserve the entrance after a real blank',
      (tester) async {
    final controller = LyricController()
      ..load('[00:00]A\n[00:01]Skipped\n[00:01]\n'
          '[00:02]Skipped\n[00:02]Also skipped\n[00:02]B')
      ..setPosition(const Duration(seconds: 2));
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: spatial));
    final s = session(tester);
    expect(s.cameraFrame!.entrance, 0);
    controller.setPosition(const Duration(milliseconds: 2500));
    await tester.pump();
    expect(s.cameraFrame!.entrance, 1);
    expect(s.paintRows.single.index, 5);
  });

  testWidgets('a shared timestamp respects the previous translation visibility',
      (tester) async {
    final controller = LyricController()
      ..load('[00:00]\n[00:02]Skipped\n[00:02]B', translation: '[00:00]A')
      ..setPosition(const Duration(seconds: 2));
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: spatial));
    final s = session(tester);
    expect(s.paintRows.single.index, 2);
    await tester.pumpWidget(host(controller,
        preset: spatial.copyWith(
            text: spatial.text.copyWith(showTranslation: false))));
    expect(s.cameraFrame!.entrance, 0);
  });

  testWidgets(
      'short cues, shared timestamps and blanks never expose skipped text',
      (tester) async {
    final controller = LyricController()
      ..load(
          '[00:00]A\n[00:01]Skipped\n[00:01]B\n[00:01.45]C\n[00:01.90]\n[00:02.3]D');
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: spatial));
    final s = session(tester);
    for (final ms in [990, 1000, 1250, 1450, 1690, 1899, 2000, 2300]) {
      controller.setPosition(Duration(milliseconds: ms));
      await tester.pump();
      expect(s.visibleIndices, isNot(contains(1)));
      if (ms == 1450) {
        expect(s.visibleIndices, [3, 2]);
      } else {
        expect(s.visibleIndices, [s.activeIndex]);
      }
    }
  });

  testWidgets('taps, wrapping and translations follow the projected paragraph',
      (tester) async {
    final controller = LyricController(document: lines(count: 9));
    addTearDown(controller.dispose);
    final preset = spatial.copyWith(
        interaction: spatial.interaction.copyWith(interactive: true));
    int? tapped;
    for (final size in [const Size(320, 540), const Size(640, 175)]) {
      await tester.pumpWidget(host(controller,
          size: size,
          preset: preset,
          onLineTap: (details) => tapped = details.index));
      final s = session(tester);
      for (var i = 0; i < 8; i++) {
        controller.setPosition(Duration(milliseconds: i * 1000 + 450));
        await tester.pump();
        final box = s.cameraTextBounds(i);
        expect(box.isFinite, isTrue);
        expect(box.intersect(Offset.zero & size), box);
        expect(_strokes(s), isNotEmpty);
        s.tapAt(box.center);
        expect(tapped, i);
      }
    }
  });
}
