import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric/src/rendering/lyric_word_layout.dart';
import 'package:flutter_lyric/src/rendering/lyric_word_painter.dart';
import 'package:flutter_lyric/src/rendering/lyric_word_raster.dart';
import 'apple_music_test_support.dart' as apple;
import 'lyric_word_compositing_test.dart' as pixels;
import 'test_support.dart' as support;

class _CountingCanvas implements Canvas {
  int images = 0;
  int paragraphs = 0;
  int layers = 0;
  int rectClips = 0;
  int pathClips = 0;

  @override
  void drawParagraph(ui.Paragraph paragraph, Offset offset) => paragraphs++;

  @override
  void clipRect(Rect rect,
      {ui.ClipOp clipOp = ui.ClipOp.intersect, bool doAntiAlias = true}) {
    expect(doAntiAlias, isFalse);
    rectClips++;
  }

  @override
  void clipPath(Path path, {bool doAntiAlias = true}) {
    expect(doAntiAlias, isFalse);
    pathClips++;
  }

  @override
  void drawImageRect(
      ui.Image image, Rect source, Rect destination, Paint paint) {
    images++;
  }

  @override
  void saveLayer(Rect? bounds, Paint paint) => layers++;
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _CameraCanvas extends _CountingCanvas {
  final masks = <ui.Image>[];
  final filters = <ColorFilter?>[];

  @override
  void clipRect(Rect rect,
      {ui.ClipOp clipOp = ui.ClipOp.intersect, bool doAntiAlias = true}) {
    // The viewport also clips its entire frame with antialiasing.
    if (!doAntiAlias) super.clipRect(rect, doAntiAlias: false);
  }

  @override
  void drawImageRect(
      ui.Image image, Rect source, Rect destination, Paint paint) {
    expect(paint.filterQuality, FilterQuality.low);
    masks.add(image);
    filters.add(paint.colorFilter);
  }
}

class _FailingImageCanvas extends _CountingCanvas {
  final int failAt;
  int imageAttempts = 0;
  int saveDepth = 0;
  _FailingImageCanvas({this.failAt = 1});

  @override
  void save() => saveDepth++;
  @override
  void saveLayer(Rect? bounds, Paint paint) {
    super.saveLayer(bounds, paint);
    saveDepth++;
  }

  @override
  void restore() {
    saveDepth--;
    expect(saveDepth, greaterThanOrEqualTo(0));
  }

  @override
  void drawImageRect(
      ui.Image image, Rect source, Rect destination, Paint paint) {
    imageAttempts++;
    if (imageAttempts == failAt) {
      throw Exception('Simulated deferred image rasterization failure');
    }
    super.drawImageRect(image, source, destination, paint);
  }
}

LyricWordLine _line(String text, {double fontSize = 24}) => LyricWordLine(
    LyricLine(start: Duration.zero, text: text),
    ResolvedWordStyle(
        text: TextStyle(fontFamily: 'Ahem', fontSize: fontSize),
        translation: const TextStyle(),
        direction: TextDirection.ltr,
        textAlign: TextAlign.start,
        textScale: 1,
        locale: null,
        effects: const LyricWordEffects(),
        translationSpacing: 0),
    10000,
    const Duration(seconds: 1));

LyricDocument _document(String text, {String? timedText}) =>
    LyricDocument(lines: [
      LyricLine(start: Duration.zero, text: text, words: [
        LyricWord(
            text: timedText ?? text,
            start: Duration.zero,
            end: const Duration(seconds: 1)),
      ]),
    ]);

Future<Uint8List> _render(WidgetTester tester, void Function(Canvas) paint,
    double scale, Offset origin) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..scale(scale)
    ..translate(origin.dx, origin.dy);
  paint(canvas);
  final picture = recorder.endRecording();
  final result = await tester.runAsync(() async {
    final image =
        await picture.toImage((400 * scale).ceil(), (300 * scale).ceil());
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return data!.buffer.asUint8List();
  });
  picture.dispose();
  return result!;
}

void _expectAlphaCeiling(
    Uint8List image, Color foreground, Color background, String context) {
  var maximum = 0;
  for (var index = 3; index < image.length; index += 4) {
    maximum = math.max(maximum, image[index]);
  }
  // Compute source-over independently: legacy Color.alphaBlend truncates its
  // integer alpha, while the engine rounds the final shader result to 8 bits.
  final foregroundAlpha = support.channel(foreground, 'a');
  final alpha = foregroundAlpha +
      support.channel(background, 'a') * (1 - foregroundAlpha);
  expect(maximum, lessThanOrEqualTo((alpha * 255).ceil()),
      reason: '$context, glyph coverage must not be applied twice');
}

void _expectSolidColor(Uint8List image, Color color, String context) {
  var greatestError = 0.0;
  final channels = [
    support.channel(color, 'r'),
    support.channel(color, 'g'),
    support.channel(color, 'b'),
  ];
  for (var index = 0; index < image.length; index += 4) {
    for (var channel = 0; channel < 3; channel++) {
      // rawRgba is premultiplied. Check even the faintest edge pixels against
      // the intended solid hue, without unpremultiplying low alpha to 8 bits.
      greatestError = math.max(
          greatestError,
          (image[index + channel] - channels[channel] * image[index + 3])
              .abs());
    }
  }
  expect(greatestError, lessThanOrEqualTo(2),
      reason: '$context, glyph edges retain the intended solid color');
}

// A cached glyph retains its local raster phase while paragraphs rasterize at
// the current canvas phase. At a fractional origin, inspect retained coverage
// and physical position separately from the aligned, exact pixel comparison.
void _expectResampledCoverage(
    Uint8List actual,
    Uint8List expected,
    LyricWordLine line,
    double scale,
    Offset origin,
    double pop,
    double Function(int) lift,
    String context) {
  final width = (400 * scale).ceil();
  final height = (300 * scale).ceil();
  final rows = line.text.computeLineMetrics();
  final boundaries = <int>[
    0,
    for (var row = 0; row < rows.length - 1; row++)
      (((rows[row].baseline +
                          rows[row].descent +
                          rows[row + 1].baseline -
                          rows[row + 1].ascent) /
                      2 +
                  origin.dy -
                  pop) *
              scale)
          .round(),
    height,
  ];
  for (var row = 0; row < boundaries.length - 1; row++) {
    var actualMass = 0.0, expectedMass = 0.0;
    var actualX = 0.0, expectedX = 0.0;
    var actualY = 0.0, expectedY = 0.0;
    for (var y = math.max(0, boundaries[row]);
        y < math.min(height, boundaries[row + 1]);
        y++) {
      for (var x = 0; x < width; x++) {
        final index = (y * width + x) * 4;
        final a = actual[index + 3] / 255;
        final e = expected[index + 3] / 255;
        actualMass += a;
        expectedMass += e;
        actualX += x * a;
        expectedX += x * e;
        actualY += y * a;
        expectedY += y * e;
      }
    }
    if (expectedMass == 0) {
      expect(actualMass, 0, reason: '$context, transparent row $row');
      continue;
    }
    // The low-DPR edge phase changes covered area by at most 2.5%, and
    // the coverage center stays within one physical pixel in each direction.
    expect(actualMass, closeTo(expectedMass, expectedMass * .025 + 1),
        reason: '$context, row $row alpha coverage');
    expect(actualX / actualMass, closeTo(expectedX / expectedMass, 1),
        reason: '$context, row $row horizontal centroid');
    expect(actualY / actualMass, closeTo(expectedY / expectedMass, 1),
        reason: '$context, row $row vertical centroid');
  }

  bool interior(Uint8List image, int x, int y) {
    final center = (y * width + x) * 4;
    if (image[center + 3] < 20) return false;
    for (var dy = -1; dy <= 1; dy++) {
      for (var dx = -1; dx <= 1; dx++) {
        final nearby = ((y + dy) * width + x + dx) * 4;
        for (var channel = 0; channel < 4; channel++) {
          if ((image[nearby + channel] - image[center + channel]).abs() > 1) {
            return false;
          }
        }
      }
    }
    return true;
  }

  // Check premultiplied colors only inside individual glyph slices, away from
  // their independently moving edges and the highlight's varying tail.
  var checked = 0;
  for (final character in line.characters) {
    for (final clip in character.clips) {
      final rect = Rect.fromLTRB(
              (clip.left + origin.dx) * scale,
              (clip.top + origin.dy - lift(character.ordinal)) * scale,
              (clip.right + origin.dx) * scale,
              (clip.bottom + origin.dy - lift(character.ordinal)) * scale)
          .deflate(2);
      for (var y = math.max(1, rect.top.ceil());
          y < math.min(height - 1, rect.bottom.floor());
          y++) {
        for (var x = math.max(1, rect.left.ceil());
            x < math.min(width - 1, rect.right.floor());
            x++) {
          if (!interior(actual, x, y) || !interior(expected, x, y)) continue;
          final index = (y * width + x) * 4;
          for (var channel = 0; channel < 4; channel++) {
            final a = actual[index + channel];
            final e = expected[index + channel];
            expect(a, closeTo(e, 2),
                reason: '$context, glyph interior at ($x, $y)');
          }
          checked++;
        }
      }
    }
  }
  if (scale > 1 && expected.any((channel) => channel != 0)) {
    expect(checked, greaterThan(0), reason: '$context, interior samples');
  }
}

// Move a fixed frame by a quarter of a physical pixel and track the
// vertical center of coverage. Snapped glyphs would jump in whole pixels.
Future<void> _expectSubpixelMotion(
    WidgetTester tester, void Function(Canvas) paint) async {
  double? start;
  for (var i = 0; i <= 4; i++) {
    final rgba = await _render(tester, paint, 2, Offset(20, 20 + i / 8));
    var mass = 0, moment = 0;
    for (var a = 3; a < rgba.length; a += 4) {
      mass += rgba[a];
      moment += rgba[a] * (a ~/ (800 * 4));
    }
    expect(mass, greaterThan(0));
    start ??= moment / mass;
    expect(moment / mass - start, closeTo(i / 4, .03), reason: 'frame $i');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('projected wrapped words keep descenders and one gradient',
      (tester) async {
    // At this height the ink itself overlaps before the lift. No shared cut
    // between rows can preserve the bottom of g and the tops of fi.
    const style = TextStyle(
        fontFamily: 'Ahem',
        fontSize: 42,
        height: .98,
        color: Color(0xFFFFFFFF));
    const gradient = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF00FFFF), Color(0xFFFF00FF)]);
    const preset = LyricPreset(
      displayMode: LyricDisplayMode.activeLine,
      layout: LyricLayoutConfig(textAlign: TextAlign.start),
      text: LyricTextConfig(activeTextStyle: style),
      effects: LyricEffectsConfig(
          camera: LyricCamera.spatial(),
          highlight: LyricHighlight.gradient(gradient)),
      motion: LyricMotionConfig(wordEffects: LyricWordEffects(lift: 3)),
    );
    final controller = LyricController(
        document: LyricDocument.parse('[0,3000]yy g (0,1000)fi(2000,1000)'),
        initialPosition: const Duration(seconds: 1));
    addTearDown(controller.dispose);
    await tester.pumpWidget(
        support.host(controller, size: const Size(140, 240), preset: preset));
    final state = support.session(tester);
    final line = state.layout!.wordLine(0, true);
    expect(line.rows, hasLength(3));
    expect(line.segments.first.boxes, hasLength(2));
    final cache = LyricWordRasterCache();
    addTearDown(cache.clear);
    final bounds = Offset.zero & line.text.size;
    final step = line.rows[1].baseline - line.rows.first.baseline;
    void row(Canvas c, String text, double y) {
      final painter = TextPainter(
          textDirection: TextDirection.ltr,
          text: TextSpan(text: text, style: style))
        ..layout();
      painter.paint(c, Offset(0, y));
      painter.dispose();
    }

    const origin = Offset(20, 20);
    final expected = await _render(tester, (c) {
      c.save();
      c.translate(0, -3);
      c.saveLayer(bounds.inflate(10), Paint());
      row(c, 'yy', 0);
      row(c, 'g', step);
      c.drawRect(
          bounds.inflate(10),
          Paint()
            ..blendMode = BlendMode.srcIn
            ..shader = gradient.createShader(bounds));
      c.restore();
      c.restore();
      row(c, 'fi', 2 * step);
    }, 2, origin);
    for (final raster in [null, cache]) {
      final painter =
          LyricWordPainter(state, rasterCache: raster, pixelRatio: 2);
      final actual =
          await _render(tester, (c) => painter.paint(c, line, 0, 1), 2, origin);
      pixels.expectCoverage(actual, expected, 'raster=${raster != null}');
    }
    expect(cache.debugEntryCount, 1);
    final failing = _FailingImageCanvas();
    LyricWordPainter(state, rasterCache: cache, pixelRatio: 2)
        .paint(failing, line, 0, 1);
    expect(failing.imageAttempts, 1);
    expect(failing.saveDepth, 0);
    expect(cache.debugBytes, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('camera preview and gradient share the same wrapped glyphs',
      (tester) async {
    const base = Color(0xB3FFFFFF);
    const preset = LyricPreset(
      displayMode: LyricDisplayMode.activeLine,
      text: LyricTextConfig(
        textStyle: TextStyle(color: base),
        activeTextStyle: TextStyle(
            fontFamily: 'Ahem',
            fontSize: 42,
            height: 1.1,
            color: Color(0xBDBBC9F5)),
      ),
      effects: LyricEffectsConfig(
          camera: LyricCamera.spatial(showLines: false),
          highlight: LyricHighlight.gradient(
              LinearGradient(colors: [Color(0xFF88FCFF), Color(0xFFE7C2FF)]))),
      motion: LyricMotionConfig(wordEffects: LyricWordEffects(lift: 3)),
    );
    final controller = LyricController(
        document: LyricDocument.parse(
            '[10615,3000]yy (10615,1000)g (11615,1000)fi(12615,1000)'),
        initialPosition: const Duration(seconds: 9));
    addTearDown(controller.dispose);
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(devicePixelRatio: 2),
      child:
          support.host(controller, size: const Size(140, 240), preset: preset),
    ));
    final state = support.session(tester);
    _CameraCanvas frame() {
      final canvas = _CameraCanvas();
      state.painter!.paint(canvas, state.size);
      return canvas;
    }

    expect(state.activity(0), 0);
    final preview = frame();
    expect(preview.masks, hasLength(3));
    expect(preview.filters,
        everyElement(const ColorFilter.mode(base, BlendMode.srcIn)));
    expect(preview.layers, 0);
    expect(preview.paragraphs, 0);
    final mask = preview.masks.first;
    expect(preview.masks, everyElement(same(mask)));
    await _expectSubpixelMotion(
        tester, (c) => state.painter!.paint(c, state.size));
    controller.setPosition(const Duration(milliseconds: 10715));
    await tester.pump();
    expect(state.activity(0), 1);
    final active = frame();
    expect(active.masks, isNotEmpty);
    expect(active.masks, everyElement(same(mask)));
    expect(active.filters, everyElement(isNull));
    expect(state.wordRasterCache.debugEntryCount, 1);
    controller.setPosition(const Duration(seconds: 9));
    await tester.pump();
    expect(frame().masks, [mask, mask, mask]);
    state.wordRasterCache.reject(state.layout!.wordLine(0, true).spaced);
    final fallback = frame();
    expect(fallback.masks, isEmpty);
    expect(fallback.paragraphs, 3);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('camera word masks follow subpixel motion between frames',
      (tester) async {
    const preset = LyricPreset(
      displayMode: LyricDisplayMode.activeLine,
      text: LyricTextConfig(
          activeTextStyle: TextStyle(
              fontFamily: 'Ahem',
              fontSize: 42,
              height: 1.1,
              color: Color(0xFFFFFFFF))),
      effects: LyricEffectsConfig(
          camera: LyricCamera.spatial(),
          highlight: LyricHighlight.gradient(
              LinearGradient(colors: [Color(0xFF88FCFF), Color(0xFFE7C2FF)]))),
      motion: LyricMotionConfig(wordEffects: LyricWordEffects(lift: 3)),
    );
    final controller = LyricController(
        document: _document('g'), initialPosition: const Duration(seconds: 1));
    addTearDown(controller.dispose);
    await tester.pumpWidget(support.host(controller, preset: preset));
    final state = support.session(tester);
    final line = state.layout!.wordLine(0, true);
    final cache = LyricWordRasterCache();
    addTearDown(cache.clear);
    final painter = LyricWordPainter(state, rasterCache: cache, pixelRatio: 2);
    await _expectSubpixelMotion(tester, (c) => painter.paint(c, line, 0, 1));
    expect(cache.debugEntryCount, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  LyricDocument longLines() => LyricDocument(
      lines: List.generate(
          10,
          (i) => LyricLine(
              start: Duration(seconds: i * 4),
              text: '$i ${'ABCD EFGH ' * 7}')));

  testWidgets('steady float prepares just the next long line across frames',
      (tester) async {
    final controller = LyricController(
        document: longLines(), initialPosition: const Duration(seconds: 2));
    addTearDown(controller.dispose);
    await tester.pumpWidget(support.host(controller,
        preset: LyricPresets.appleMusic, size: const Size(400, 640)));
    final state = support.session(tester);
    final layout = state.layout!;
    final cache = state.wordRasterCache;
    final next = layout.metric(1);
    expect(cache.debugEntryCount, 1);
    expect(next.debugCharactersComputed, isFalse);
    const tick = Duration(milliseconds: 16);
    await tester.pump(tick);
    expect(next.debugCharactersComputed, isTrue);
    expect(next.debugWordMaskComputed, isFalse);
    await tester.pump(tick);
    expect(next.debugWordMaskComputed, isTrue);
    expect(cache.debugEntryCount, 2);
    final atlas = cache.get(layout.wordLine(1, true), state.devicePixelRatio);
    await tester.pump(tick);
    expect(layout.metric(2).debugWordLineComputed, isFalse);
    controller.setPosition(const Duration(milliseconds: 4200));
    await tester.pump();
    await tester.pump(tick);
    expect(cache.get(layout.wordLine(1, true), state.devicePixelRatio),
        same(atlas));
    expect(layout.metric(2).debugWordLineComputed, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(cache.debugEntryCount, 0);
  });

  testWidgets('height changes preserve line positions and prepared glyphs',
      (tester) async {
    final controller = LyricController(
        document: longLines(), initialPosition: const Duration(seconds: 6));
    addTearDown(controller.dispose);
    final preset = LyricPresets.appleMusic;
    Future<void> resize(double height, {double width = 400}) =>
        tester.pumpWidget(support.host(controller,
            preset: preset, size: Size(width, height)));
    await resize(440);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    final state = support.session(tester);
    final layout = state.layout!;
    final cache = state.wordRasterCache;
    expect(cache.debugEntryCount, 2);
    LyricWordRaster? atlas(int i) =>
        cache.get(layout.wordLine(i, true), state.devicePixelRatio);
    final current = atlas(1);
    final next = atlas(2);
    final anchor = preset.layout.activeAnchor;
    final center =
        layout.lineTop(1, 1) + layout.anchorOffsetY(1, true, anchor.target);
    for (final height in [360.5, 205.0, 147.25, 440.0]) {
      await resize(height);
      expect(state.layout, same(layout));
      expect(layout.viewSize.height, height);
      expect(state.following, isTrue);
      expect(center - state.scrollY, closeTo(anchor.resolve(height), .001));
      expect(state.scrollController.position.viewportDimension, height);
      expect(cache.debugEntryCount, 2);
      expect(atlas(1), same(current));
      expect(atlas(2), same(next));
    }
    await resize(300, width: 320);
    expect(state.layout, isNot(same(layout)));
    expect(current!.image.debugDisposed, isTrue);
    expect(next!.image.debugDisposed, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('replacing the document between preparation frames is safe',
      (tester) async {
    final controller = LyricController(
        document: longLines(), initialPosition: const Duration(seconds: 2));
    addTearDown(controller.dispose);
    await tester.pumpWidget(support.host(controller,
        preset: LyricPresets.appleMusic, size: const Size(400, 640)));
    final state = support.session(tester);
    await tester.pump(const Duration(milliseconds: 16));
    expect(state.layout!.metric(1).debugCharactersComputed, isTrue);
    controller.loadDocument(_document('Replacement'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(state.layout!.metrics.single.line.text, 'Replacement');
    expect(state.wordRasterCache.debugEntryCount, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('scaled long lines reuse coverage through the highlight tail',
      (tester) async {
    final controller = LyricController(
        document: longLines(), initialPosition: const Duration(seconds: 2));
    addTearDown(controller.dispose);
    await tester.pumpWidget(support.host(controller,
        preset: LyricPresets.appleMusic, size: const Size(400, 640)));
    final state = support.session(tester);
    const tick = Duration(milliseconds: 16);
    await tester.pump(tick);
    await tester.pump(tick);
    controller.setPosition(const Duration(milliseconds: 4200));
    await tester.pump();
    await tester.pump(tick);
    final painter = LyricWordPainter(state,
        rasterCache: state.wordRasterCache, pixelRatio: state.devicePixelRatio);
    final line = state.layout!.wordLine(1, true);
    expect(state.visualState(1).scale, lessThan(1));
    final scaled = _CountingCanvas();
    painter.paint(scaled, line, 1, state.activity(1));
    expect(scaled.layers, greaterThan(0));
    expect(scaled.paragraphs, 0);
    expect(
        scaled.images,
        greaterThanOrEqualTo(
            line.characters.where((c) => c.clips.isNotEmpty).length));

    // The entering line must keep the same paragraph when the two endpoint
    // colors are identical, even at fractional transition progress.
    final span = line.text.text;
    for (var i = 0; i < 10; i++) {
      await tester.pump(tick);
      expect(line.text.text, same(span));
    }

    await tester.pump(const Duration(milliseconds: 300));
    expect(state.visualState(1).scale, 1);
    final resting = _CountingCanvas();
    painter.paint(resting, line, 1, state.activity(1));
    expect(resting.paragraphs, greaterThan(1));
    expect(resting.layers, scaled.layers);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('failed transition image draws resume with balanced layers',
      (tester) async {
    final controller = LyricController(
        document: longLines(), initialPosition: const Duration(seconds: 2));
    addTearDown(controller.dispose);
    await tester.pumpWidget(support.host(controller,
        preset: LyricPresets.appleMusic, size: const Size(400, 640)));
    final state = support.session(tester);
    // Put the soft highlight boundary in the first glyph.
    controller.setPosition(const Duration(milliseconds: 4010));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    final line = state.layout!.wordLine(1, true);
    for (final failAt in [1, 2]) {
      final cache = LyricWordRasterCache();
      addTearDown(cache.clear);
      final canvas = _FailingImageCanvas(failAt: failAt);
      LyricWordPainter(state,
              rasterCache: cache, pixelRatio: state.devicePixelRatio)
          .paint(canvas, line, 1, state.activity(1));
      expect(canvas.imageAttempts, failAt);
      expect(canvas.saveDepth, 0);
      expect(canvas.paragraphs, greaterThan(0));
      expect(cache.debugBytes, 0);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('scaled partial highlights retain coverage at fractional DPR',
      (tester) async {
    final controller = LyricController(document: longLines());
    addTearDown(controller.dispose);
    await tester.pumpWidget(support.host(controller,
        preset: LyricPresets.appleMusic, size: const Size(400, 640)));
    controller.setPosition(const Duration(milliseconds: 4200));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    final state = support.session(tester);
    final line = state.layout!.wordLine(1, true);
    const ratio = 2.75;
    final original = LyricWordRasterCache();
    final optimized = LyricWordRasterCache();
    addTearDown(original.clear);
    addTearDown(optimized.clear);
    // Populate the reference with the glyph atlas alone.
    original.get(line, ratio);
    Future<Uint8List> render(LyricWordRasterCache cache) =>
        _render(tester, (canvas) {
          canvas.scale(.92);
          LyricWordPainter(state, rasterCache: cache, pixelRatio: ratio)
              .paint(canvas, line, 1, state.activity(1));
        }, ratio, const Offset(23.75, 17.35));
    final reference = await render(original);
    final actual = await render(optimized);
    var mass = 0, difference = 0;
    for (var i = 3; i < actual.length; i += 4) {
      mass += reference[i];
      difference += (actual[i] - reference[i]).abs();
    }
    expect(mass, greaterThan(0));
    expect(difference / mass, lessThan(.01));
  });

  testWidgets('unclaimed ink is retained and invalidated on span changes',
      (tester) async {
    final line = _line('A' * 24, fontSize: 12);
    addTearDown(line.dispose);
    // A shaping gap not claimed by any moving glyph stays in place.
    line.characters.removeLast();
    final cache = LyricWordRasterCache();
    addTearDown(cache.clear);
    final atlas = cache.get(line, 2,
        transition: LyricPresets.appleMusic.motion.lineTransition)!;
    final expected = await _render(tester, (canvas) {
      canvas.clipPath(line.characterCutouts, doAntiAlias: false);
      line.text.paint(canvas, Offset.zero);
    }, 2, const Offset(20, 20));
    expect(expected.any((channel) => channel > 0), isTrue);
    final actual = await _render(tester, (canvas) {
      expect(atlas.paintRemainder(canvas, line), isTrue);
    }, 2, const Offset(20, 20));
    pixels.expectCoverage(actual, expected, 'unclaimed ink');
    expect(
        atlas.bytes, greaterThan(atlas.image.width * atlas.image.height * 4));
    expect(cache.debugBytes, atlas.bytes);
    line.text.text = TextSpan(
        text: line.source.text,
        style: line.style.text.copyWith(color: const Color(0xFF123456)));
    expect(atlas.paintRemainder(_CountingCanvas(), line), isFalse);
    cache.clear();
    expect(cache.debugBytes, 0);
  });

  testWidgets('lookahead skips short, oversized and superseded lines',
      (tester) async {
    const start = Duration(seconds: 4);
    final text = 'ABCD ' * 10;
    final oversized = 'A' * 257;
    for (final next in [
      LyricLine(start: start, text: 'Short'),
      LyricLine(start: start, text: oversized),
      LyricLine(start: start, text: text, translation: oversized),
      LyricLine(
          start: start,
          text: text,
          words: List.filled(257, const LyricWord(text: 'A', start: start))),
      LyricLine(start: start, text: text),
    ]) {
      final document = LyricDocument(lines: [
        LyricLine(start: Duration.zero, text: text),
        next,
        if (next.text == text && next.translation == null && next.words == null)
          LyricLine(start: start, text: 'Same timestamp'),
      ]);
      final controller = LyricController(
          document: document, initialPosition: const Duration(seconds: 2));
      addTearDown(controller.dispose);
      await tester.pumpWidget(
          support.host(controller, preset: LyricPresets.appleMusic));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      expect(support.session(tester).layout!.metric(1).debugWordLineComputed,
          isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  test(
      'raster cache reuses images, bounds memory, and disposes evicted entries',
      () {
    final cache = LyricWordRasterCache();
    addTearDown(cache.clear);
    final lines = List.generate(6, (i) => _line('ABCD $i'));
    addTearDown(() => lines.forEach((line) => line.dispose()));
    final first = cache.get(lines[0], 1);
    expect(first, isNotNull);
    expect(cache.get(lines[0], 1), same(first));
    final second = cache.get(lines[1], 1)!;
    cache.get(lines[2], 1);
    cache.get(lines[3], 1);
    // Reading the first image makes the second one the least recently used.
    expect(cache.get(lines[0], 1), same(first));
    cache.get(lines[4], 1);
    expect(cache.debugEntryCount, LyricWordRasterCache.maxEntries);
    expect(
        cache.debugBytes, inInclusiveRange(1, LyricWordRasterCache.maxBytes));
    expect(second.image.debugDisposed, isTrue);
    expect(cache.get(lines[0], 1), same(first));
    final beforeDprChange = first!;
    final larger = cache.get(lines[0], 2)!;
    expect(larger, isNot(same(beforeDprChange)));
    expect(larger.bytes, greaterThan(beforeDprChange.bytes));
    expect(cache.debugEntryCount, 1);
    expect(beforeDprChange.image.debugDisposed, isTrue);
    cache.clear();
    expect(cache.debugEntryCount, 0);
    expect(cache.debugBytes, 0);
    expect(larger.image.debugDisposed, isTrue);
  });

  test('oversized and invalid requests fall back without retaining images', () {
    final cache = LyricWordRasterCache();
    addTearDown(cache.clear);
    final normal = _line('ABCD');
    final oversized = _line('A', fontSize: 2500);
    addTearDown(normal.dispose);
    addTearDown(oversized.dispose);
    for (final ratio in [0.0, -1.0, double.nan, double.infinity]) {
      expect(cache.get(normal, ratio), isNull);
    }
    expect(cache.get(oversized, 3), isNull);
    expect(cache.get(oversized, 3), isNull);
    expect(cache.debugEntryCount, 0);
    expect(cache.debugBytes, 0);
    final raster = cache.get(normal, 1);
    expect(raster, isNotNull);
    cache.reject(normal);
    expect(cache.get(normal, 1), isNull);
    expect(cache.debugEntryCount, 0);
    expect(cache.debugBytes, 0);
    expect(raster!.image.debugDisposed, isTrue);
    cache.clear();
    expect(cache.get(normal, 1), isNotNull);
  });

  testWidgets(
      'uniform characters use cached images; partial tails stay layered',
      (tester) async {
    final controller = LyricController(document: _document('ABCD EFGH IJKL'));
    addTearDown(controller.dispose);
    final cache = LyricWordRasterCache();
    addTearDown(cache.clear);
    await tester.pumpWidget(apple.host(controller,
        preset: apple.quiet.copyWith(
            motion: apple.quiet.motion.copyWith(
                wordEffects: apple.quiet.motion.wordEffects
                    .copyWith(floatAmplitude: 1.4)))));
    final state = apple.session(tester);
    final line = state.layout!.wordLine(0, true);
    final count = line.characters.where((c) => c.clips.isNotEmpty).length;
    for (final position in [0, 1000, 500]) {
      controller.setPosition(Duration(milliseconds: position));
      final optimized = _CountingCanvas();
      LyricWordPainter(state, rasterCache: cache)
          .paint(optimized, line, 0, .65);
      final fallback = _CountingCanvas();
      LyricWordPainter(state).paint(fallback, line, 0, .65);
      expect(fallback.images, 0);
      expect(fallback.layers, count);
      expect(optimized.images + optimized.layers, count);
      if (position == 500) {
        expect(optimized.layers, greaterThan(0));
        expect(optimized.layers, lessThan(count));
        expect(optimized.images, greaterThan(0));
      } else {
        expect(optimized.images, count);
        expect(optimized.layers, 0);
      }
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('failed image draw rejects the atlas and balances fallback saves',
      (tester) async {
    final controller = LyricController(document: _document('ABCD'));
    addTearDown(controller.dispose);
    final cache = LyricWordRasterCache();
    addTearDown(cache.clear);
    await tester.pumpWidget(apple.host(controller,
        preset: apple.quiet.copyWith(
            motion: apple.quiet.motion.copyWith(
                wordEffects: apple.quiet.motion.wordEffects
                    .copyWith(floatAmplitude: 1.4)))));
    final state = apple.session(tester);
    final line = state.layout!.wordLine(0, true);
    final count = line.characters.where((c) => c.clips.isNotEmpty).length;
    final canvas = _FailingImageCanvas();
    for (var frame = 1; frame <= 2; frame++) {
      LyricWordPainter(state, rasterCache: cache).paint(canvas, line, 0, 1);
      expect(canvas.imageAttempts, 1);
      expect(canvas.layers, count * frame);
      expect(canvas.saveDepth, 0);
      expect(cache.debugEntryCount, 0);
      expect(cache.debugBytes, 0);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('72 wrapped characters at DPR 3 fit the raster budget',
      (tester) async {
    final text = List.filled(6, 'ABCD EFGH I ').join();
    expect(text.characters.length, 72);
    final controller = LyricController(document: _document(text));
    addTearDown(controller.dispose);
    await tester.pumpWidget(support.host(controller,
        preset: LyricPresets.appleMusic, size: const Size(400, 360)));
    final state = support.session(tester);
    final line = state.layout!.wordLine(0, true);
    final cache = LyricWordRasterCache();
    addTearDown(cache.clear);
    final canvas = _CountingCanvas();
    LyricWordPainter(state, rasterCache: cache, pixelRatio: 3)
        .paint(canvas, line, 0, 1);
    final visible = line.characters.where((c) => c.clips.isNotEmpty);
    expect(canvas.rectClips, visible.where((c) => c.clips.length == 1).length);
    // Only the cutouts for the full paragraph and disjoint graphemes need paths.
    expect(
        canvas.pathClips, 1 + visible.where((c) => c.clips.length > 1).length);
    expect(canvas.images, visible.length);
    expect(canvas.layers, 0);
    expect(cache.debugEntryCount, 1);
    expect(cache.debugBytes, lessThanOrEqualTo(LyricWordRasterCache.maxBytes));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('a multi-box grapheme keeps separate clips in both paint paths', () {
    final line = _line('AB');
    addTearDown(line.dispose);
    final glyph = LyricWordCharacter(
        0,
        0,
        2,
        const [
          Rect.fromLTWH(0, 0, 12, 24),
          Rect.fromLTWH(24, 0, 12, 24),
        ],
        null);
    line.characters
      ..clear()
      ..add(glyph);
    final canvas = _CountingCanvas();
    glyph.clip(canvas);
    expect(canvas.pathClips, 1);
    expect(canvas.rectClips, 0);
    final cache = LyricWordRasterCache();
    addTearDown(cache.clear);
    final atlas = cache.get(line, 2.75);
    atlas!.paintCharacter(canvas, 0, .5, Paint());
    expect(canvas.pathClips, 2);
    expect(canvas.rectClips, 0);
  });

  for (final highlight in [
    const LyricHighlight.none(),
    const LyricHighlight.gradient(
        LinearGradient(colors: [Color(0xFFCC2233), Color(0xFF3344DD)])),
  ]) {
    testWidgets(
        'unsupported highlight retains paragraph float: ${highlight.enabled ? 'gradient' : 'disabled'}',
        (tester) async {
      final controller = LyricController(document: _document('ABCD'));
      addTearDown(controller.dispose);
      final cache = LyricWordRasterCache();
      addTearDown(cache.clear);
      await tester.pumpWidget(apple.host(controller,
          preset: apple.quiet.copyWith(
              effects: apple.quiet.effects.copyWith(highlight: highlight),
              motion: apple.quiet.motion.copyWith(
                  wordEffects: apple.quiet.motion.wordEffects.copyWith(
                      floatAmplitude: 1.4, floatMode: LyricFloatMode.all)))));
      final state = apple.session(tester);
      final line = state.layout!.wordLine(0, true);
      final canvas = _CountingCanvas();
      LyricWordPainter(state, rasterCache: cache).paint(canvas, line, 0, 1);
      expect(canvas.images, 0);
      expect(canvas.layers, greaterThanOrEqualTo(line.characters.length));
      expect(cache.debugEntryCount, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('unmatched characters keep their paragraph rendering',
      (tester) async {
    final controller = LyricController(
        document: _document('ABCD EFGH', timedText: 'ABCD'),
        initialPosition: const Duration(seconds: 1));
    addTearDown(controller.dispose);
    final cache = LyricWordRasterCache();
    addTearDown(cache.clear);
    await tester.pumpWidget(apple.host(controller,
        preset: apple.quiet.copyWith(
            motion: apple.quiet.motion.copyWith(
                wordEffects: apple.quiet.motion.wordEffects
                    .copyWith(floatAmplitude: 1.4)))));
    final state = apple.session(tester);
    final line = state.layout!.wordLine(0, true);
    final canvas = _CountingCanvas();
    LyricWordPainter(state, rasterCache: cache).paint(canvas, line, 0, 1);
    final characters = line.characters.where((c) => c.clips.isNotEmpty);
    expect(canvas.layers, characters.where((c) => c.segment == null).length);
    expect(canvas.images, characters.where((c) => c.segment != null).length);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('view refreshes DPR and releases stale layout/font/style atlases',
      (tester) async {
    final controller = LyricController(document: _document('ABCD EFGH'));
    addTearDown(controller.dispose);
    var preset = LyricPresets.appleMusic;
    Future<void> show(double dpr, {double width = 400}) =>
        tester.pumpWidget(MediaQuery(
            data: MediaQueryData(devicePixelRatio: dpr),
            child: support.host(controller,
                preset: preset, size: Size(width, 360))));
    await show(1);
    final state = support.session(tester);
    final firstLayout = state.layout!;
    final cache = state.wordRasterCache;
    final line = firstLayout.wordLine(0, true);
    final first = cache.get(line, 1);
    await show(2);
    expect(state.layout, same(firstLayout));
    expect(state.devicePixelRatio, 2);
    expect(cache.debugEntryCount, 1);
    expect(first!.image.debugDisposed, isTrue);
    await show(2, width: 240);
    expect(state.layout, isNot(same(firstLayout)));
    final resized = state.layout!;
    state.fontsChanged();
    expect(cache.debugEntryCount, 0);
    await tester.pump();
    expect(state.layout, isNot(same(resized)));
    final beforeStyle = state.layout!.wordLine(0, true);
    preset = preset.copyWith(
        text: preset.text.copyWith(
            textStyle: preset.text.textStyle
                .copyWith(color: const Color(0x55336699))));
    await show(2, width: 240);
    expect(state.layout!.wordLine(0, true), isNot(same(beforeStyle)));
    controller.loadDocument(_document('NEW LYRICS'));
    expect(cache.debugEntryCount, 0);
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    expect(cache.debugEntryCount, 0);
    expect(cache.debugBytes, 0);
  });

  for (final text in ['ABCD EFGH IJKL MNOP', 'אבגד אבגד אבגד אבגד']) {
    testWidgets('cached slices retain wrapped subpixel coverage: $text',
        (tester) async {
      final controller = LyricController(document: _document(text));
      addTearDown(controller.dispose);
      for (final base in [
        const Color(0x00000000),
        const Color(0x70408020),
      ]) {
        await tester.pumpWidget(apple.host(controller,
            preset: apple.unscaled.copyWith(
                text: apple.unscaled.text.copyWith(
                    textStyle: TextStyle(
                        fontFamily: 'Ahem',
                        fontSize: 27.5,
                        height: 1.25,
                        color: base)),
                effects: apple.unscaled.effects.copyWith(
                    highlight: const LyricHighlight.solid(Color(0xB0EEAA55),
                        tailFadeWidth: 17.3)),
                motion: apple.unscaled.motion.copyWith(
                    wordEffects: apple.unscaled.motion.wordEffects
                        .copyWith(lift: 2.5, floatAmplitude: 2.7)))));
        await tester.pump(const Duration(milliseconds: 1370));
        final state = apple.session(tester);
        final line = state.layout!.wordLine(0, true);
        expect(line.text.computeLineMetrics().length, greaterThan(1));
        for (final scale in [1.0, 2.75]) {
          final cache = LyricWordRasterCache();
          addTearDown(cache.clear);
          for (final origin in [
            Offset(32 / scale, 36 / scale),
            const Offset(32.35, 36.65),
          ]) {
            for (final position in [0, 351, 1000]) {
              controller.setPosition(Duration(milliseconds: position));
              final actual = await _render(
                  tester,
                  (canvas) => LyricWordPainter(state,
                          baseColor: base,
                          rasterCache: cache,
                          pixelRatio: scale)
                      .paint(canvas, line, 0, .65),
                  scale,
                  origin);
              final expected = await _render(
                  tester,
                  (canvas) => LyricWordPainter(state, baseColor: base)
                      .paint(canvas, line, 0, .65),
                  scale,
                  origin);
              final context =
                  '$text, base=$base, position=$position, scale=$scale';
              final foreground = support.withAlphaValue(const Color(0xB0EEAA55),
                  support.channel(const Color(0xB0EEAA55), 'a') * .65);
              final active = Color.alphaBlend(foreground, base);
              _expectAlphaCeiling(actual, foreground, base, context);
              if (position == 0 ||
                  position == 1000 ||
                  support.channel(base, 'a') == 0) {
                _expectSolidColor(
                    actual, position == 0 ? base : active, context);
              }
              if (origin == const Offset(32.35, 36.65)) {
                final pop = state.wordPopLift(0, line.segments.single);
                _expectResampledCoverage(
                    actual,
                    expected,
                    line,
                    scale,
                    origin,
                    pop,
                    (ordinal) => pop + state.characterFloatLift(0, ordinal),
                    context);
              } else {
                pixels.expectCoverage(actual, expected, context);
              }
            }
          }
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
