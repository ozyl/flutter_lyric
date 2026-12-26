// @dart=3.8

import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric_example/mist_backdrop.dart';
import 'package:flutter_test/flutter_test.dart';

const _key = ValueKey('mist');

Future<Uint8List> _pixels(WidgetTester tester, {double ratio = 1}) async {
  final target = tester.renderObject<RenderRepaintBoundary>(find.byKey(_key));
  return (await tester.runAsync(() async {
    final image = await target.toImage(pixelRatio: ratio);
    final pixels = await image.toByteData();
    image.dispose();
    return pixels!.buffer.asUint8List();
  }))!;
}

void main() {
  late LyricController clock;
  setUp(() => clock = LyricController());
  tearDown(() => clock.dispose());

  Widget stage(Widget child, {bool reduce = false}) => MediaQuery(
    data: MediaQueryData(disableAnimations: reduce),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(
          key: _key,
          child: SizedBox(width: 120, height: 210, child: child),
        ),
      ),
    ),
  );

  testWidgets('mist holds on pause and returns to the same clouds on seek', (
    tester,
  ) async {
    final backdrop = MistBackdrop(controller: clock, jade: false);
    await tester.pumpWidget(stage(backdrop));
    final first = await _pixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(await _pixels(tester), orderedEquals(first));

    clock.setPosition(const Duration(seconds: 3));
    await tester.pump();
    expect(await _pixels(tester), isNot(orderedEquals(first)));
    clock.setPosition(Duration.zero);
    await tester.pump();
    expect(await _pixels(tester), orderedEquals(first));

    await tester.pumpWidget(stage(backdrop, reduce: true));
    clock.setPosition(const Duration(seconds: 9));
    await tester.pump();
    expect(await _pixels(tester), orderedEquals(first));
    await tester.pumpWidget(stage(const MistBackdrop(jade: true)));
    final jade = await _pixels(tester);
    final center = 4 * (90 * 120 + 60);
    expect(jade[center + 1], greaterThan(jade[center]));
    expect(first[center + 2], greaterThan(first[center + 1]));
  });

  testWidgets('magnified clouds stay smooth in both palettes', (tester) async {
    for (final jade in [false, true]) {
      await tester.pumpWidget(stage(MistBackdrop(jade: jade)));
      final pixels = await _pixels(tester, ratio: 3);
      int brightness(int x, int y) {
        final i = 4 * (y * 360 + x);
        return pixels[i] + pixels[i + 1] + pixels[i + 2];
      }

      // A smooth gradient cancels across the two diagonals of a small
      // square. A checkerboard reinforces the difference. Allow for motes.
      var rough = 0, samples = 0;
      for (var y = 180; y < 390; y++) {
        for (var x = 15; x < 345; x++) {
          final a = brightness(x, y) + brightness(x + 4, y + 4);
          final b = brightness(x + 4, y) + brightness(x, y + 4);
          if ((a - b).abs() >= 8) rough++;
          samples++;
        }
      }
      expect(rough / samples, lessThan(.02));
    }
  });

  testWidgets('cone follows the thumb and gives the drag position priority', (
    tester,
  ) async {
    Widget beam({double? fraction, bool reduce = false}) => stage(
      MistBeam(
        controller: clock,
        duration: const Duration(seconds: 10),
        jade: true,
        trackInset: 10,
        fraction: fraction,
      ),
      reduce: reduce,
    );

    // Find the brightest pixel just above the slider.
    Future<int> peak() async {
      final pixels = await _pixels(tester);
      var max = 0, index = -1;
      for (var x = 0; x < 120; x++) {
        final alpha = pixels[(207 * 120 + x) * 4 + 3];
        if (alpha > max) {
          index = x;
          max = alpha;
        }
      }
      return index;
    }

    await tester.pumpWidget(beam());
    expect(await peak(), closeTo(10, 2));
    clock.setPosition(const Duration(seconds: 8));
    await tester.pump();
    expect(await peak(), closeTo(90, 2));
    await tester.pumpWidget(beam(fraction: .3));
    expect(await peak(), closeTo(40, 2));
    clock.setPosition(const Duration(seconds: 10));
    await tester.pump();
    expect(await peak(), closeTo(40, 2));
    await tester.pumpWidget(beam());
    expect(await peak(), closeTo(110, 2));
    await tester.pumpWidget(beam(reduce: true));
    expect(await peak(), -1);
  });
}
