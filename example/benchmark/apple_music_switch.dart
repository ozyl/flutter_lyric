// @dart=3.8

// Run from example/ with flutter run --profile -t benchmark/apple_music_switch.dart.
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/foundation.dart' show debugPrintSynchronously;
import 'package:flutter/widgets.dart';
import 'package:flutter_lyric/flutter_lyric.dart';

final _binding = WidgetsFlutterBinding.ensureInitialized();
final _samples = <FrameTiming>[];
final _windows = <({String name, int start, int end})>[];

int get _now => _binding.currentSystemFrameTimeStamp.inMicroseconds;

Future<void> _wait(int ms) async {
  await Future<void>.delayed(Duration(milliseconds: ms));
  await _binding.endOfFrame;
}

Future<void> main() async {
  _binding.addTimingsCallback(_samples.addAll);
  final controller = LyricController();
  const phrase =
      'Waves across the sea. Waves across the ocean. Waves across the ocean.';
  const preset = LyricPresets.appleMusic;
  final view = _binding.platformDispatcher.views.first;
  void position(int ms) => controller.setPosition(Duration(milliseconds: ms));
  void mark(String name, int start) =>
      _windows.add((name: name, start: start, end: _now));

  // Measure the first switch on three lines before running the longer cases.
  for (final mode in ['lab', 'lrc', 'timed', 'noBlur']) {
    final startMode = _now;
    controller.loadDocument(
      LyricDocument(
        lines: List.generate(mode == 'lab' ? 3 : 32, (i) {
          final text = '${(i + 1).toString().padLeft(2, '0')} $phrase';
          final start = Duration(seconds: i * 4);
          final end = start + const Duration(seconds: 4);
          return LyricLine(
            text: text,
            start: start,
            end: mode == 'timed' ? end : null,
            translation: mode == 'timed' ? 'Translation of this lyric' : null,
            words: mode == 'timed'
                ? [LyricWord(text: text, start: start, end: end)]
                : null,
          );
        }),
      ),
    );
    position(2000);
    runApp(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 400,
            height: 640,
            child: LyricView(
              key: ValueKey(mode),
              controller: controller,
              preset: mode == 'noBlur'
                  ? preset.copyWith(
                      effects: preset.effects.copyWith(
                        distanceBlur: const LyricDistanceBlur(),
                      ),
                    )
                  : preset,
            ),
          ),
        ),
      ),
    );
    await _wait(950);
    mark('$mode/load', startMode);
    debugPrintSynchronously(
      'LYRIC mode=$mode size=${view.physicalSize.width}x${view.physicalSize.height} '
      'dpr=${view.devicePixelRatio} hz=${view.display.refreshRate}',
    );
    final paused = _now;
    await _wait(600);
    mark('$mode/pause', paused);
    final count = mode == 'lab' ? 1 : 8;
    final switches = _now;
    for (var i = 1; i <= count; i++) {
      final change = _now;
      position(i * 4000 + 200);
      await _wait(500);
      mark('$mode/switch', change);
      final settling = _now;
      await _wait(240);
      mark('$mode/settle', settling);
    }
    mark('$mode/cycle', switches);
    if (mode == 'lab') continue;
    final playing = _now;
    while (_now - playing < 1200000) {
      position(33000 + (_now - playing) ~/ 1000);
      await _binding.endOfFrame;
    }
    mark('$mode/play', playing);
    final seek = _now;
    for (var i = 9; i < 29; i++) {
      position(i * 4000 + 200);
      await _wait(50);
    }
    mark('$mode/seek', seek);
    await _wait(900);
  }
  // Frame timings can arrive in batches. Classify by vsync, not delivery time.
  await _wait(1200);
  _binding.removeTimingsCallback(_samples.addAll);
  final groups = <String, List<FrameTiming>>{};
  for (final window in _windows) {
    final frames = _samples.where((frame) {
      final t = frame.timestampInMicroseconds(FramePhase.vsyncStart);
      return t > window.start && t <= window.end;
    }).toList();
    (groups[window.name] ??= []).addAll(frames);
    if (window.name.endsWith('/switch')) {
      (groups['${window.name}-first3'] ??= []).addAll(frames.take(3));
    }
  }
  groups.forEach(_report);
  runApp(
    const Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: Text('Profile complete')),
    ),
  );
  await _binding.endOfFrame;
  controller.dispose();
  debugPrintSynchronously('LYRIC done');
}

void _report(String name, List<FrameTiming> frames) {
  if (frames.isEmpty) {
    debugPrintSynchronously('LYRIC $name no samples');
    return;
  }
  String stats(Duration Function(FrameTiming) read) {
    final values = frames.map((f) => read(f).inMicroseconds).toList()..sort();
    String quantile(double q) =>
        (values[(values.length * q).ceil() - 1] / 1000).toStringAsFixed(2);
    return '${quantile(.5)}/${quantile(.95)}/${quantile(1)}';
  }

  int over(int limit) => frames
      .where(
        (f) =>
            f.buildDuration.inMicroseconds > limit ||
            f.rasterDuration.inMicroseconds > limit,
      )
      .length;
  debugPrintSynchronously(
    'LYRIC $name n=${frames.length} '
    'ui=${stats((f) => f.buildDuration)} raster=${stats((f) => f.rasterDuration)} '
    'over60=${over(16666)} over120=${over(8333)} over90=${over(11111)} over50=${over(20000)}',
  );
}
