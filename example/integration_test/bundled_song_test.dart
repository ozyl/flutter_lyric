// @dart=3.8

import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric_example/demo_songs.dart';
import 'package:flutter_lyric_example/main.dart' as app;
import 'package:flutter_lyric_example/playback_controls.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the bundled recording decodes and seeks to its timed lyrics', (
    tester,
  ) async {
    await app.main();
    await tester.pump();
    PlaybackControls controls() =>
        tester.widget<PlaybackControls>(find.byType(PlaybackControls));
    Future<void> waitFor(bool Function() condition) async {
      await tester.pump();
      final deadline = DateTime.now().add(const Duration(seconds: 20));
      while (!condition() && DateTime.now().isBefore(deadline)) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(condition(), isTrue);
      expect(controls().error, isNull);
    }

    await waitFor(() => !controls().loading);
    expect(controls().song, beyondTheMirror);
    expect(controls().duration.inMilliseconds, closeTo(173662, 1500));
    final controller = tester
        .widget<LyricView>(find.byType(LyricView))
        .controller;
    expect(controller.document!.title, beyondTheMirror.title);
    for (final index in [0, 16, 0]) {
      final line = controller.document!.lines[index];
      final target = line.start + const Duration(milliseconds: 500);
      controls().onSeek(target);
      await waitFor(
        () =>
            (controller.position - target).abs() <
            const Duration(milliseconds: 500),
      );
      expect(controller.activeLineIndex, index);
      expect(controls().playing, isFalse);
    }
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
