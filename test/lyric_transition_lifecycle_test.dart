import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_support.dart';

void main() {
  testWidgets('switching to a scrolling countdown drops a retained exit',
      (tester) async {
    final controller =
        LyricController(initialPosition: const Duration(seconds: 10))
          ..load('[0,1000]A(0,1000)\n[1000,1000]B(1000,1000)\n'
              '[10000,1000]C(10000,1000)');
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller,
        preset: LyricPresets.cinema
            .copyWith(countdown: const LyricCountdown.none())));
    final state = session(tester);
    final exiting = state.layout;
    controller.setPosition(const Duration(milliseconds: 9900));
    await tester.pump();
    expect(state.visibleIndices, [2, 1]);
    expect(state.layoutFor(2), same(exiting));

    // The countdown targets the paragraph still fading in the old layout.
    // It must never be measured against the one-entry layout for row 1.
    await tester.pumpWidget(host(controller, preset: const LyricPreset()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(state.hasCountdown, isTrue);
    expect(state.layoutFor(2), same(state.layout));
    expect(state.layout, isNot(same(exiting)));
    expect(state.focus, 2);
    expect(state.activity(2), 0);
    expect(state.semanticIndex, 2);
  });

  testWidgets('dual-style scale only measures the two changing active heights',
      (tester) async {
    final controller = LyricController(
        document: lines(), initialPosition: const Duration(seconds: 12));
    addTearDown(controller.dispose);
    await tester.pumpWidget(host(controller,
        preset: quietPreset.copyWith(
            motion: quietPreset.motion
                .copyWith(lineTransition: const LyricLineTransition()))));
    final state = session(tester);
    final layout = state.layout!;
    final candidates = state.visibleIndices
        .where((i) => i != 12 && i != 13)
        .map(layout.metric)
        .toList();
    expect(candidates, isNotEmpty);
    final before = [for (final row in candidates) row.debugPainterCount];
    expect(before, contains(2));
    controller.setPosition(const Duration(seconds: 13));
    expect([for (final row in candidates) row.debugPainterCount], before);
    await tester.pumpAndSettle();
    expect(state.activeIndex, 13);
  });
}
