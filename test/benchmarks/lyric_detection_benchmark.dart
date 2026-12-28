// From the package root: dart test/benchmarks/lyric_detection_benchmark.dart
// Measure in-memory detection and both parse paths without I/O or layout.
import 'dart:io';

import 'package:flutter_lyric/src/model/lyric_document.dart';
import 'package:flutter_lyric/src/parser/lyric_parser.dart';

void main() {
  stdout.writeln('Median µs/call       lines    detect      auto  explicit');
  _examples();
  for (final count in [100, 1000, 5000]) {
    String lines(String Function(int) line) =>
        List.generate(count, (i) => line(i * 3000)).join('\n');

    final qrc = lines(
        (t) => '[$t,3000]' + _words((word, dt) => '$word(${t + dt},500)'));
    _measure('QRC', qrc, QrcParser());
    if (count == 5000) continue;
    _measure(
        'QRC + YRC marker', qrc.replaceFirst(']', '](1,2,3)'), QrcParser());
    _measure(
        'LRC', lines((t) => '[${_clock(t)}]${_tokens.join()}'), LrcParser());
    _measure(
        'A2',
        lines((t) =>
            '[${_clock(t)}]' +
            _words((word, dt) => '<${_clock(t + dt)}>$word') +
            '<${_clock(t + 3000)}>'),
        EnhancedLrcParser());
    _measure(
        'YRC',
        lines((t) =>
            '[$t,3000]' + _words((word, dt) => '(${t + dt},500,0)$word')),
        YrcParser());
    _measure(
        'KRC',
        lines((t) => '[$t,3000]' + _words((word, dt) => '<$dt,500,0>$word')),
        KrcParser());
    if (count == 100) {
      _measure(
          'LYS',
          lines((t) => '[4]' + _words((word, dt) => '$word(${t + dt},500)')),
          LysParser());
      _measure(
          'LYL',
          '[type:LyricifyLines]\n' +
              lines((t) => '[$t,${t + 3000}]${_tokens.join()}'),
          LylParser());
      _measure(
          'ESLRC',
          lines((t) =>
              '[${_clock(t)}]' +
              _words((word, dt) => '$word[${_clock(t + dt + 500)}]')),
          EslrcParser());
      _measure('SPL', lines((t) => '[${_clock(t)}]${_tokens.join()}\n译文'),
          SplParser());
    }
  }
}

const _tokens = ['示', '例 ', 'Test ', '가 ', 'か', 'な'];

String _words(String Function(String, int) encode) => [
      for (var i = 0; i < _tokens.length; i++) encode(_tokens[i], i * 500)
    ].join();

String _clock(int ms) => '${(ms ~/ 60000).toString().padLeft(2, '0')}:'
    '${(ms ~/ 1000 % 60).toString().padLeft(2, '0')}.'
    '${(ms % 1000).toString().padLeft(3, '0')}';

// CI also runs the library in isolation, without the newer example package.
void _examples() {
  if (!Directory('example').existsSync()) return;
  const prefix = 'example/assets/beyond_the_mirror';
  final qrc = File('$prefix.qrc').readAsStringSync();
  final translation = File('$prefix.trans.lrc').readAsStringSync();
  final lrc = QrcParser().parse(qrc).lines.map((line) {
    return '[${_clock(line.start.inMilliseconds)}]${line.text}';
  }).join('\n');
  final xml = '<Lyric_1 LyricType="1" LyricContent="$qrc"/>';
  _measure('Example LRC', lrc, LrcParser(), translation);
  _measure('Example XML QRC', xml, QrcParser(), translation);
  _measure('Example raw QRC', qrc, QrcParser(), translation);
}

void _measure(String name, String source, LyricParser parser,
    [String? translation]) {
  int parse(LyricParser? selected) =>
      LyricDocument.parse(source, parser: selected, translation: translation)
          .lines
          .length;

  final lines = parse(parser);
  if (lines == 0) throw StateError('No lyrics parsed for $name');
  final operations = <int Function()>[
    () => detectLyricParser(source).runtimeType == parser.runtimeType ? 1 : 0,
    () => parse(null),
    () => parse(parser),
  ];
  final samples = [for (final _ in operations) <double>[]];
  const warmup = 3;
  const rounds = 9;
  final batch = (3000 ~/ lines).clamp(1, 50).toInt();
  for (var round = 0; round < warmup + rounds; round++) {
    // Rotate which path runs first so every path sees each position equally.
    for (var step = 0; step < operations.length; step++) {
      final index = (round + step) % operations.length;
      final operation = operations[index];
      var checksum = 0;
      final watch = Stopwatch()..start();
      for (var i = 0; i < batch; i++) {
        checksum += operation();
      }
      watch.stop();
      if (checksum != batch * (index == 0 ? 1 : lines)) {
        throw StateError('Unexpected parser or line count for $name');
      }
      if (round >= warmup) {
        samples[index].add(watch.elapsedMicroseconds / batch);
      }
    }
  }
  final row = samples.map((values) {
    values.sort();
    return values[rounds ~/ 2].toStringAsFixed(1).padLeft(10);
  });
  stdout.writeln(
      '${name.padRight(20)}${lines.toString().padLeft(6)}${row.join()}');
}
