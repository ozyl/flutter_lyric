// @dart=3.8

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lyric_example/demo_songs.dart';
import 'package:flutter_lyric_example/spatial_player.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('only completion fades the scene and drifts the star layer', (
    tester,
  ) async {
    Future<void> show({required bool completed, bool reduced = false}) =>
        tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  SpatialSky(completed: completed),
                  SpatialOutro(
                    completed: completed,
                    child: const SizedBox.expand(),
                  ),
                ],
              ),
            ),
          ),
        );
    double opacity() => tester
        .widget<FadeTransition>(
          find.descendant(
            of: find.byType(SpatialOutro),
            matching: find.byType(FadeTransition),
          ),
        )
        .opacity
        .value;
    final drift = find.descendant(
      of: find.byType(SpatialSky),
      matching: find.byType(Transform),
    );

    await show(completed: false);
    expect(opacity(), 1);
    expect(drift, findsNothing);
    await show(completed: true);
    final start = tester.widget<Transform>(drift).transform;
    await tester.pump(const Duration(milliseconds: 450));
    expect(opacity(), inExclusiveRange(0, 1));
    await tester.pump(const Duration(seconds: 2));
    expect(opacity(), 0);
    expect(tester.widget<Transform>(drift).transform, isNot(start));
    await show(completed: false);
    await tester.pump();
    expect(opacity(), 1);
    expect(drift, findsNothing);
    await show(completed: true, reduced: true);
    await tester.pump();
    expect(opacity(), 0);
    expect(drift, findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('spatial sky blends covers and respects reduced motion', (
    tester,
  ) async {
    addTearDown(rootBundle.clear);
    final sky = find.byType(SpatialSky);
    Future<void> show(String? cover, {bool reduceMotion = false}) =>
        tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(disableAnimations: reduceMotion),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: SpatialSky(coverAsset: cover),
            ),
          ),
        );

    // Compare the average red/blue balance, independent of individual stars.
    Future<double> warmth() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(sky);
      return (await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: .1);
        final data = (await image.toByteData())!;
        image.dispose();
        var sum = 0;
        for (var i = 0; i < data.lengthInBytes; i += 4) {
          sum += data.getUint8(i) - data.getUint8(i + 2);
        }
        return sum / (data.lengthInBytes ~/ 4);
      }))!;
    }

    await show(null);
    final fallback = await warmth();
    final context = tester.element(sky);
    await tester.runAsync(() async {
      for (final song in demoSongs) {
        await precacheImage(
          ResizeImage(AssetImage(song.coverAsset!), width: 4, height: 4),
          context,
        );
      }
    });
    await show(beWhatYouWannaBe.coverAsset);
    await tester.pumpAndSettle();
    final warm = await warmth();
    await show(stay.coverAsset);
    await tester.pump(const Duration(milliseconds: 300));
    final mixed = await warmth();
    await tester.pumpAndSettle();
    final cool = await warmth();
    expect(warm - cool, greaterThan(30));
    expect(mixed, isNot(fallback));
    expect(mixed, inExclusiveRange(cool, warm));
    await show(beWhatYouWannaBe.coverAsset, reduceMotion: true);
    expect(await warmth(), warm);
    await show('assets/missing.webp', reduceMotion: true);
    await tester.pumpAndSettle();
    expect(await warmth(), fallback);
    expect(tester.takeException(), isNull);
  });
}
