// @dart=3.8

import 'package:flutter/material.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric_example/edit_preset.dart';
import 'package:flutter_lyric_example/main.dart' as app;
import 'package:flutter_lyric_example/playback_controls.dart';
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
    final deadline = DateTime.now().add(const Duration(seconds: 20));
    while (controls().loading && DateTime.now().isBefore(deadline)) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(controls().loading, isFalse);
    expect(controls().error, isNull);
    LyricPreset preset() =>
        tester.widget<LyricView>(find.byType(LyricView)).preset!;

    final card = find.byKey(const ValueKey('preset-spatial'));
    await tester.ensureVisible(card);
    // The initial Apple Music preset can keep floating while paused.
    await tester.pump();
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(preset().hasCamera, isTrue);
    expect(preset().camera.showLines, isTrue);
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
    expect(preset().camera.showLines, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
