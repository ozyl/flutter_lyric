// @dart=3.8

// Run from example/ with flutter run --profile -t benchmark/spatial.dart.
// Advance by a fixed interval per frame so each run paints the same turns.
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/foundation.dart' show debugPrintSynchronously;
import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric_example/demo_presets.dart';

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  final controller = LyricController();
  final samples = <FrameTiming>[];
  binding.addTimingsCallback(samples.addAll);
  int now() => binding.currentSystemFrameTimeStamp.inMicroseconds;
  runApp(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: SizedBox(
          width: 400,
          height: 480,
          child: LyricView(controller: controller, preset: spatialPreset),
        ),
      ),
    ),
  );
  for (final timed in [true, false]) {
    controller.loadDocument(
      LyricDocument(
        lines: List.generate(18, (i) {
          final start = Duration(seconds: i);
          final end = Duration(seconds: i + 1);
          final text = 'Spatial playback with a wrapped line $i';
          return LyricLine(
            text: text,
            start: start,
            translation: '带翻译的换行测试 $i',
            words: timed
                ? [LyricWord(text: text, start: start, end: end)]
                : null,
          );
        }),
      ),
    );
    late int start;
    for (var i = 0; i < 480; i++) {
      if (i == 120) start = now();
      controller.setPosition(Duration(microseconds: i * 1000000 ~/ 30));
      await binding.endOfFrame;
    }
    final end = now();
    // FrameTiming arrives in batches.
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    final frames = samples.where((frame) {
      final t = frame.timestampInMicroseconds(FramePhase.vsyncStart);
      return t > start && t <= end;
    }).toList();
    String stats(Duration Function(FrameTiming) read) {
      final us = frames.map((f) => read(f).inMicroseconds).toList()..sort();
      if (us.isEmpty) return 'no samples';
      return [.5, .95, .99]
          .map(
            (q) => (us[(us.length * q).ceil() - 1] / 1000).toStringAsFixed(3),
          )
          .join('/');
    }

    debugPrintSynchronously(
      'SPATIAL timed=$timed n=${frames.length} p50/95/99 ms '
      'ui=${stats((f) => f.buildDuration)} raster=${stats((f) => f.rasterDuration)}',
    );
  }
  binding.removeTimingsCallback(samples.addAll);
  runApp(const SizedBox.shrink());
  await binding.endOfFrame;
  controller.dispose();
  debugPrintSynchronously('SPATIAL done');
}
