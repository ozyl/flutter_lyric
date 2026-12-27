// @dart=3.8

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric/src/view/lyric_viewport.dart';
import 'package:flutter_lyric_example/demo_presets.dart';
import 'package:flutter_lyric_example/demo_songs.dart';
import 'package:flutter_lyric_example/preset_export.dart';
import 'package:flutter_lyric_example/show_lyric.dart';
import 'package:flutter_lyric_example/vinyl_record.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final vinyl = demoPresets.singleWhere((demo) => demo.id == 'vinyl');
  final record = find.byKey(const ValueKey('vinyl-record'));
  final rotation = find.byKey(const ValueKey('vinyl-rotation'));
  late LyricController controller;
  setUp(() {
    controller = LyricController()..load('[00:00.00]First\n[00:06.00]Next');
  });
  tearDown(() => controller.dispose());

  Widget stage({DemoSong song = beWhatYouWannaBe, bool reduce = false}) =>
      MaterialApp(
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
            child: ShowLyric(
              controller: controller,
              demo: vinyl,
              preset: vinyl.preset,
              song: song,
              showArtwork: true,
              onLineTap: (line) => controller.setPosition(line.seekPosition),
            ),
          ),
        ),
      );

  for (final size in const [Size(320, 568), Size(900, 560)]) {
    testWidgets(
      'two thirds of the record sit beside tappable lyrics at $size',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        await tester.pumpWidget(stage());
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('preview-cover')), findsNothing);
        final disc = tester.getRect(record);
        final bounds = tester.getRect(find.byType(LyricView));
        expect(disc.width, closeTo(disc.height, .01));
        expect(bounds.left - disc.left, closeTo(disc.width / 3, .01));
        expect(bounds.center.dy, closeTo(disc.center.dy, .01));

        final session = tester
            .renderObject<RenderLyricViewport>(find.byType(LyricViewport))
            .session;
        final active = session.contentRect(0).shift(bounds.topLeft);
        final next = session.contentRect(1).shift(bounds.topLeft);
        final gap = vinyl.preset.padding.resolve(TextDirection.ltr).left;
        expect(active.left - disc.right, closeTo(gap, .01));
        expect(next.left, lessThan(active.left));
        await tester.tapAt(next.center);
        await tester.pump();
        expect(controller.activeLineIndex, 1);
      },
    );
  }

  testWidgets('both ends of a tilted lyric fade together above and below', (
    tester,
  ) async {
    final key = GlobalKey();
    for (final width in [400.0, 740.0]) {
      // Ahem fills each glyph box, so we can sample along its projected axis.
      final text = 'X' * (width == 400 ? 10 : 20);
      controller.loadDocument(
        LyricDocument(
          lines: List.generate(
            7,
            (i) => LyricLine(
              start: Duration(seconds: i),
              text: text,
            ),
          ),
        ),
      );
      controller.setPosition(const Duration(seconds: 3));
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: width,
              height: 240,
              child: VinylStage(
                controller: controller,
                preset: vinyl.preset,
                wrapLyrics: (child) => RepaintBoundary(key: key, child: child),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final session = tester
          .renderObject<RenderLyricViewport>(find.byType(LyricViewport))
          .session;
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(key),
      );
      final pixels = (await tester.runAsync(() async {
        final image = await boundary.toImage();
        final data = await image.toByteData();
        image.dispose();
        return data!.buffer.asUint8List();
      }))!;
      for (final index in [1, 5]) {
        final rect = session.baseRect(index);
        final matrix = session.lineProjection(index, rect)!;
        int alpha(double x) {
          final point = MatrixUtils.transformPoint(
            matrix,
            rect.centerLeft + Offset(x, 0),
          );
          return pixels[4 *
                  (point.dy.floor() * width.toInt() + point.dx.floor()) +
              3];
        }

        final start = alpha(8);
        final end = alpha(session.layout!.metric(index).width - 8);
        expect(start, inExclusiveRange(0, 166));
        expect(end, closeTo(start, 6), reason: 'row $index at width $width');
      }
    }
  });

  testWidgets('a wrapped verse clears the rim on a short phone stage', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(288, 300);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    controller.loadDocument(
      LyricDocument(
        lines: [
          LyricLine(start: Duration.zero, text: 'One\nTwo'),
          LyricLine(
            start: const Duration(seconds: 6),
            text: 'Three\nFour\nFive\nSix',
            translation: 'Seven\nEight',
          ),
        ],
      ),
    );
    await tester.pumpWidget(stage());
    await tester.pumpAndSettle();
    final disc = tester.getRect(record);
    final viewport = find.byType(LyricViewport);
    final session = tester.renderObject<RenderLyricViewport>(viewport).session;
    final next = session.baseRect(1);
    final matrix = session.lineProjection(1, next)!;
    final start =
        tester.getTopLeft(viewport) +
        MatrixUtils.transformPoint(matrix, next.topLeft);
    expect(start.dy, lessThan(tester.getBottomLeft(viewport).dy));
    expect((start - disc.center).distance, greaterThan(disc.width / 2));
  });

  test('export keeps the arc and explains how to include the artwork', () {
    final code = exportPreset(vinyl, vinyl.preset);
    expect(code, contains('offsetX: ${vinyl.preset.edgeTransform.offsetX}'));
    expect(code, contains('example/lib/vinyl_record.dart'));
    expect(code, contains('VinylStage('));
  });

  testWidgets('vinyl follows the playback clock, song and reduced motion', (
    tester,
  ) async {
    final cover = find.descendant(of: record, matching: find.byType(Image));
    Matrix4 transform() => tester.widget<Transform>(rotation).transform;
    await tester.pumpWidget(stage());
    expect(
      tester.widget<Image>(cover).image,
      AssetImage(beWhatYouWannaBe.coverAsset!),
    );
    final paused = transform().clone();
    await tester.pump(const Duration(seconds: 1));
    expect(transform(), paused);
    controller.setPosition(const Duration(seconds: 6));
    await tester.pump();
    expect(transform().entry(1, 0), closeTo(1, .001));

    await tester.pumpWidget(stage(song: stay, reduce: true));
    expect(tester.widget<Image>(cover).image, AssetImage(stay.coverAsset!));
    Matrix4? reduced() => rotation.evaluate().isEmpty ? null : transform();
    final still = reduced()?.clone();
    controller.setPosition(const Duration(seconds: 12));
    await tester.pump();
    expect(reduced(), still);
  });
}
