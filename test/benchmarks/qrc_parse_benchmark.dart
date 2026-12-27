// flutter test test/benchmarks/qrc_parse_benchmark.dart --reporter expanded
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parse equal-length QRC lines with and without a word timestamp', () {
    const timing = '(0,1000)';
    for (final length in [1000, 2000, 4000]) {
      final text = 'a' * length;
      final line = '[0,1000]$text';
      final timed = '$line$timing';
      final missing = '$line${'a' * timing.length}';
      expect(LyricDocument.parse(timed).lines.single.text, text);
      expect(LyricDocument.parse(missing).lines, isEmpty);

      // ignore: avoid_print
      print('QRC $length characters, median µs/parse '
          'with timestamp=${_medianMicros(timed)} '
          'without timestamp=${_medianMicros(missing)}');
    }
  });
}

String _medianMicros(String source) {
  const batchSize = 10;
  final samples = <int>[];
  for (var run = 0; run < 7; run++) {
    final watch = Stopwatch()..start();
    for (var i = 0; i < batchSize; i++) {
      LyricDocument.parse(source);
    }
    watch.stop();
    if (run >= 2) samples.add(watch.elapsedMicroseconds);
  }
  samples.sort();
  return (samples[samples.length ~/ 2] / batchSize).toStringAsFixed(1);
}
