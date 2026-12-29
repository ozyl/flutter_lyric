import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_support.dart';

const _size = Size(100, 100);
const _white = Color(0xFFFFFFFF);
const _style =
    TextStyle(fontFamily: 'Ahem', fontSize: 20, color: Color(0xFF000000));
final _preset = quietPreset.copyWith(
  layout: quietPreset.layout.copyWith(
    contentAlignment: LyricContentAlignment.start,
    textAlign: TextAlign.start,
    padding: EdgeInsets.zero,
    activeAnchor: const LyricAnchor.pixels(50),
  ),
  text: quietPreset.text.copyWith(
    textStyle: _style,
    activeTextStyle: _style,
  ),
  effects: quietPreset.effects
      .copyWith(highlight: const LyricHighlight.solid(_white)),
);

// Read actual glyph coverage. Two misplaced highlights can have the correct
// combined width even when neither word has the correct progress.
Future<Uint8List> _pixels(WidgetTester tester) async {
  final view = session(tester);
  final recorder = ui.PictureRecorder();
  view.painter!.paint(Canvas(recorder), view.size);
  final picture = recorder.endRecording();
  final bytes = await tester.runAsync(() async {
    final image = await picture.toImage(100, 100);
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return data!.buffer.asUint8List();
  });
  picture.dispose();
  return bytes!;
}

List<int> _glyph(Uint8List pixels, int x, int y) =>
    List.generate(20, (i) => pixels[4 * (y * 100 + x + i)]);

int _lit(Uint8List pixels, int x, int y) =>
    _glyph(pixels, x, y).where((value) => value > 128).length;

void main() {
  final samples = {
    'TTML': LyricDocument.parse(
        '<p begin="0s"><span begin="0s" end="8s">A</span>'
        '<span begin="1s" end="2s">B</span></p>',
        parser: TtmlParser()),
    'LYS': LyricDocument.parse('[2]A(0,8000)B(1000,1000)'),
    'QRC': LyricDocument.parse('[0,8000]A(0,8000)B(1000,1000)'),
    'YRC': LyricDocument.parse('[0,8000](0,8000,0)A(1000,1000,0)B'),
    'KRC': LyricDocument.parse('[0,8000]<0,8000,0>A<1000,1000,0>B'),
  };
  // Sample while both words are active, after B finishes, and on a seek.
  const coverage = {
    1600: [4, 12],
    2000: [5, 20],
    4000: [10, 20],
    0: [0, 0],
    8000: [20, 20],
  };
  for (final sample in samples.entries) {
    for (final mode in LyricLayoutMode.values) {
      testWidgets('${sample.key} keeps overlapping words independent in $mode',
          (tester) async {
        final controller = LyricController(document: sample.value);
        addTearDown(controller.dispose);
        await tester.pumpWidget(host(controller,
            preset: _preset.copyWith(
                layout: _preset.layout.copyWith(layoutMode: mode)),
            size: _size));
        for (final frame in coverage.entries) {
          controller.setPosition(Duration(milliseconds: frame.key));
          await tester.pump();
          final pixels = await _pixels(tester);
          expect([_lit(pixels, 0, 50), _lit(pixels, 20, 50)], frame.value,
              reason: 'position ${frame.key}ms');
        }
      });
    }
  }

  for (final mode in LyricLayoutMode.values) {
    for (final direction in TextDirection.values) {
      final rtl = direction == TextDirection.rtl;
      final leftAligned = _preset.copyWith(
          layout: _preset.layout.copyWith(
        layoutMode: mode,
        textAlign: TextAlign.left,
        contentAlignment:
            rtl ? LyricContentAlignment.end : LyricContentAlignment.start,
      ));
      for (final timed in [false, true]) {
        testWidgets(
            'directional gradient follows $direction ($mode, timed: $timed)',
            (tester) async {
          final controller = LyricController()
            ..load(timed ? '[0,4000]ABCD(0,4000)' : '[00:00]AB\n[00:04]CD')
            ..setPosition(const Duration(seconds: 2));
          addTearDown(controller.dispose);
          final preset = leftAligned.copyWith(
              effects: leftAligned.effects.copyWith(
                  highlight: const LyricHighlight.gradient(LinearGradient(
            begin: AlignmentDirectional.centerStart,
            end: AlignmentDirectional.centerEnd,
            colors: [Color(0xFFFF0000), Color(0xFF0000FF)],
          ))));
          await tester.pumpWidget(host(controller,
              preset: preset, direction: direction, size: _size));
          // Both cases light the first two glyphs. Compare red intensity
          // inside them so a hardcoded direction cannot pass this test.
          final pixels = await _pixels(tester);
          final left = _glyph(pixels, 0, 50)[5];
          final right = _glyph(pixels, 20, 50)[15];
          expect(left, rtl ? lessThan(right) : greaterThan(right));
        });
      }

      testWidgets('directional gradient meets its fade in $direction ($mode)',
          (tester) async {
        final controller = LyricController()
          ..load('[0,4000]ABCD(0,4000)')
          ..setPosition(const Duration(seconds: 2));
        addTearDown(controller.dispose);
        final preset = leftAligned.copyWith(
            effects: leftAligned.effects.copyWith(
                highlight: const LyricHighlight.gradient(
          LinearGradient(
            begin: AlignmentDirectional.centerStart,
            end: AlignmentDirectional.centerEnd,
            colors: [Color(0xFFFF0000), Color(0xFF0000FF)],
          ),
          tailFadeWidth: 20,
        )));
        await tester.pumpWidget(host(controller,
            preset: preset, direction: direction, size: _size));
        // Halfway through 80 px of text plus a 20 px fade, the solid
        // portion ends at 30 px. Neither color should jump there.
        final pixels = await _pixels(tester);
        final edge = 4 * (50 * 100 + 30);
        for (final channel in [0, 2]) {
          expect(
              pixels[edge + channel], closeTo(pixels[edge - 4 + channel], 30));
        }
        expect(pixels[edge] + pixels[edge + 2], greaterThan(200));
      });

      testWidgets(
          'sequential RTL words follow text order in $direction ($mode)',
          (tester) async {
        // Also test a right-to-left run inside a left-to-right paragraph.
        final prefix = rtl ? '' : 'A(0,1000)';
        final controller = LyricController()
          ..load('[0,4000]${prefix}א(1000,1000)ב(2000,1000)');
        addTearDown(controller.dispose);
        await tester.pumpWidget(host(controller,
            preset: leftAligned, direction: direction, size: _size));
        final painter = session(tester).layout!.metric(0).activeTextPainter;
        bool lit(Uint8List pixels, int offset) {
          final box = painter
              .getBoxesForSelection(
                  TextSelection(baseOffset: offset, extentOffset: offset + 1))
              .single;
          for (var y = 40; y < 60; y++) {
            for (var x = box.left.ceil(); x < box.right.floor(); x++) {
              if (pixels[4 * (y * 100 + x)] > 128) return true;
            }
          }
          return false;
        }

        final first = rtl ? 0 : 1;
        for (final second in [2, 3, 1]) {
          controller.setPosition(Duration(seconds: second));
          await tester.pump();
          final pixels = await _pixels(tester);
          final actual = [lit(pixels, first), lit(pixels, first + 1)];
          expect(actual, [second >= 2, second >= 3],
              reason: 'position ${second}s');
        }
      });
    }

    testWidgets('only the timed occurrence of a repeated word lights in $mode',
        (tester) async {
      final controller = LyricController()
        ..load('<p begin="0s">A <span begin="1s" end="2s">A</span></p>',
            parser: TtmlParser());
      addTearDown(controller.dispose);
      await tester.pumpWidget(host(controller,
          preset: _preset.copyWith(
              layout: _preset.layout.copyWith(layoutMode: mode)),
          size: _size));
      for (final frame in {1000: 0, 1500: 10, 2000: 20, 500: 0}.entries) {
        controller.setPosition(Duration(milliseconds: frame.key));
        await tester.pump();
        final pixels = await _pixels(tester);
        expect(_glyph(pixels, 0, 50), everyElement(0));
        expect(_lit(pixels, 40, 50), frame.value);
      }
    });

    for (final suffix in [false, true]) {
      final where = suffix ? 'after' : 'between';
      testWidgets('the fade skips untimed text $where words in $mode',
          (tester) async {
        const second = '<span begin="1s" end="2s">C</span>';
        final rest = suffix ? '${second}B' : 'B$second';
        final controller = LyricController()
          ..load('<p begin="0s"><span begin="0s" end="1s">A</span>$rest</p>',
              parser: TtmlParser());
        addTearDown(controller.dispose);
        final preset = _preset.copyWith(
          layout: _preset.layout.copyWith(layoutMode: mode),
          effects: _preset.effects.copyWith(
              highlight: const LyricHighlight.solid(_white, tailFadeWidth: 16)),
        );
        await tester.pumpWidget(host(controller, preset: preset, size: _size));
        for (final ms in [1000, 1800, 2000]) {
          controller.setPosition(Duration(milliseconds: ms));
          await tester.pump();
          final pixels = await _pixels(tester);
          expect(_lit(pixels, 0, 50), 20);
          expect(_glyph(pixels, suffix ? 40 : 20, 50), everyElement(0));
          if (ms == 2000) expect(_lit(pixels, suffix ? 20 : 40, 50), 20);
        }
      });
    }
  }

  testWidgets('a word can finish before the preceding text starts',
      (tester) async {
    final controller = LyricController()
      ..load(
          '<p begin="0s"><span begin="3s" end="5s">A</span>'
          '<span begin="0s" end="1s">B</span></p>',
          parser: TtmlParser())
      ..setPosition(const Duration(seconds: 1));
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller, preset: _preset, size: _size));
    final pixels = await _pixels(tester);
    expect([_lit(pixels, 0, 50), _lit(pixels, 20, 50)], [0, 20]);
  });

  for (final spaceInside in [false, true]) {
    testWidgets(
        'overlapping words keep their fade at a wrap (space inside: $spaceInside)',
        (tester) async {
      final first = spaceInside ? 'A </span>' : 'A</span> ';
      final controller = LyricController()
        ..load(
            '<p begin="0s"><span begin="0s" end="8s">$first'
            '<span begin="1s" end="2s">B</span></p>',
            parser: TtmlParser())
        ..setPosition(const Duration(seconds: 2));
      addTearDown(controller.dispose);
      final preset = _preset.copyWith(
          effects: _preset.effects.copyWith(
              highlight: const LyricHighlight.gradient(
                  LinearGradient(colors: [_white, Color(0xFFFFBB88)]),
                  tailFadeWidth: 4)));
      await tester.pumpWidget(
          host(controller, preset: preset, size: const Size(30, 100)));
      expect(session(tester).layout!.metric(0).activeMetrics, hasLength(2));
      final pixels = await _pixels(tester);
      // A's fade spans x=2..6, while B on the second row has finished.
      final a = _glyph(pixels, 0, 40);
      expect(a.first, 255);
      expect(a[3], inExclusiveRange(0, 255));
      expect(a.skip(6), everyElement(0));
      expect(_lit(pixels, 0, 60), 20);
    });
  }
}
