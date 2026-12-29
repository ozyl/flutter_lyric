// @dart=3.8

import 'package:flutter/material.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric_example/edit_preset.dart';
import 'package:flutter_lyric_example/just_audio_progress_source.dart';
import 'package:flutter_lyric_example/main.dart' as app;
import 'package:flutter_lyric_example/playback_controls.dart';
import 'package:flutter_lyric_example/spatial_player.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('switch to Spatial and edit lines with semantics enabled', (
    tester,
  ) async {
    await app.main();
    await tester.pump();
    PlaybackControls controls() =>
        tester.widget<PlaybackControls>(find.byType(PlaybackControls));
    Future<void> waitFor(bool Function() condition) async {
      final deadline = DateTime.now().add(const Duration(seconds: 20));
      while (!condition() && DateTime.now().isBefore(deadline)) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(condition(), isTrue);
      expect(controls().error, isNull);
    }

    await waitFor(() => !controls().loading);
    LyricView view() => tester.widget<LyricView>(find.byType(LyricView));
    LyricPreset preset() => view().preset!;

    // The initial Apple Music preset can keep floating while paused.
    await tester.tap(find.byKey(const ValueKey('preset-filter-immersive')));
    await tester.pump();
    final card = find.byKey(const ValueKey('preset-spatial'));
    await tester.ensureVisible(card);
    await tester.pump();
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(preset().hasCamera, isTrue);
    expect(preset().effects.camera.showLines, isTrue);
    final controller = view().controller;
    final source = controller.progressSource! as JustAudioProgressSource;
    await source.player.setVolume(0);
    final target =
        controller.document!.lines.first.start +
        const Duration(milliseconds: 500);
    controls().onSeek(target);
    await waitFor(
      () => controller.position >= target - const Duration(milliseconds: 100),
    );
    final scene = find.byType(LyricView);
    expect(scene, isNot(paints..line()));
    final before = controller.activeLineIndex;
    controls().onPlay();
    await waitFor(() => controls().playing && controller.isAdvancing);
    await tester.pump(const Duration(milliseconds: 800));
    expect(scene, paints..line());
    await tester.tap(find.byKey(const ValueKey('open-spatial-player')));
    await tester.pump();
    expect(
      tester.getRect(find.byType(LyricView)),
      tester.getRect(find.byType(SpatialPlayer)),
    );
    expect(view().controller, same(controller));
    expect(scene, paints..line());
    await waitFor(
      () => controls().playing && controller.activeLineIndex != before,
    );
    controls().onPlay();
    await waitFor(() => !controls().playing && !controller.isAdvancing);
    await tester.pump(const Duration(milliseconds: 600));
    expect(scene, paints..line());
    bool completed() =>
        tester.widget<SpatialSky>(find.byType(SpatialSky)).completed;
    expect(completed(), isFalse, reason: 'Pause should hold the lyrics');
    final outro = controls().duration - const Duration(seconds: 2);
    controls().onSeek(outro);
    await waitFor(
      () => controller.position >= outro - const Duration(milliseconds: 250),
    );
    controls().onPlay();
    await waitFor(completed);
    expect(controls().playing, isFalse);
    await tester.pump(const Duration(milliseconds: 1000));
    expect(scene, isNot(paints..line()));
    controls().onPlay();
    await waitFor(
      () =>
          !completed() &&
          controls().playing &&
          controller.position < const Duration(seconds: 3),
    );
    controls().onPlay();
    await waitFor(() => !controls().playing);
    await tester.tap(find.byKey(const ValueKey('exit-spatial-player')));
    await tester.pumpAndSettle();
    expect(find.byType(SpatialPlayer), findsNothing);
    expect(view().controller, same(controller));
    if (find.byType(EditPreset).evaluate().isEmpty) {
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const ValueKey('inspector-tab-2')));
    await tester.pumpAndSettle();
    final toggle = find.byKey(const ValueKey('toggle-spatialLines'));
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(preset().hasCamera, isTrue);
    expect(preset().effects.camera.showLines, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
