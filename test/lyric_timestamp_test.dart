import 'dart:convert';

import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_test/flutter_test.dart';

class _ShiftedQrcParser extends QrcParser {
  final markers = <String>[];

  @override
  ({Duration start, Duration duration}) extractTime(String time) {
    markers.add(time);
    final (:start, :duration) = super.extractTime(time);
    return (
      start: start + const Duration(milliseconds: 100),
      duration: duration + const Duration(milliseconds: 50),
    );
  }
}

void main() {
  const tooLong = '99999999999999999999999999';
  const wraps = '9223372036854776';
  const limit = 9007199254740; // Largest whole ms within 2^53 - 1 µs.

  final sources = {
    'QRC': '[$tooLong,1]X(0,1)\n[$wraps,1]X(0,1)\n[$limit,1]X(0,1)\n'
        '[0,1]X($tooLong,1)\n[0,1]X($limit,1)\n[1000,500]A(1000,500)',
    'YRC': '[$tooLong,1](0,1,0)X\n[$wraps,1](0,1,0)X\n[$limit,1](0,1,0)X\n'
        '[0,1](0,$tooLong,0)X\n[0,1]($limit,1,0)X\n[1000,500](1000,500,0)A',
    'KRC': '[$wraps,1]<0,1,0>X\n[$limit,1]<0,1,0>X\n'
        '[1,1]<$limit,0,0>X\n[1,1]<${limit - 1},1,0>X\n[1000,500]<0,500,0>A',
    'LYS': '[1]X($wraps,1)\n[1]X($limit,1)\n[1]A(1000,500)',
    'LYL': '[type:LyricifyLines]\n[0,$wraps]X\n[0,${limit + 1}]X\n[1000,1500]A',
  };
  for (final entry in sources.entries) {
    test('unusable ${entry.key} timestamps cannot hide valid LRC rows', () {
      // Only the last row in each sample has a usable time range.
      final bad = entry.value.substring(0, entry.value.lastIndexOf('\n'));
      final all = LyricParser.withTtml();
      expect(all.canParse(bad), isFalse);
      for (final parser in <LyricParser?>[null, all]) {
        final lines = LyricDocument.parse(
          '\uFEFF$bad\r\n[00:01]Good\n[00:02]More',
          parser: parser,
          translation: '[00:01]OK',
        ).lines;
        expect(lines.map((line) => line.text), ['Good', 'More']);
        expect(lines.first.translation, 'OK');
      }
    });

    test('${entry.key} keeps the next lyric and translation after overflow',
        () {
      final line = LyricDocument.parse(entry.value, translation: '[00:01]OK')
          .lines
          .single;
      expect(line.text, 'A');
      expect(line.translation, 'OK');
      expect(line.start.inMilliseconds, 1000);
      expect(line.end!.inMilliseconds, 1500);
    });
  }

  test('empty and reversed LYL ranges cannot hide a valid inline lyric', () {
    const input = '[type:LyricifyLines]\n[1,1]X\n[8,4]Y\n[00:01]A<00:02>B';
    expect(LylParser().canParse(input), isFalse);
    expect(LyricDocument.parse(input).lines.single.text, 'AB');
  });

  test('a valid second word still identifies its format before LRC', () {
    for (final source in [
      '[0,2]X($limit,1)A(1,1)',
      '[0,2]男：($limit,1,0)X(1,1,0)A',
      '[0,2]<$limit,1,0>X<1,1,0>A',
      '[1]X($limit,1)A(1,1)',
    ]) {
      final line = LyricDocument.parse('$source\n[00:01]Other').lines.single;
      expect(line.text, 'A', reason: source);
      expect(line.words!.single.start.inMilliseconds, 1, reason: source);
    }
  });

  test('an unusable YRC row cannot select the JSON credits over QRC', () {
    const input = '{"t":0,"c":[{"tx":"credit"}]}\n'
        '[0,1]($limit,1,0)X\n[1000,500]A(1000,500)';
    for (final parsers in [
      null,
      [YrcParser(), QrcParser()]
    ]) {
      final doc = LyricParser.autoDetect(input, parsers: parsers);
      expect(doc.lines.single.text, 'A');
    }
  });

  test('an overflowing word does not swallow adjacent valid words', () {
    for (final source in [
      '[0,2]A(0,1)X($limit,1)B(1,1)',
      '[0,2](0,1,0)A($limit,1,0)X(1,1,0)B',
      '[0,2]<0,1,0>A<$limit,1,0>X<1,1,0>B',
      '[1]A(0,1)X($limit,1)B(1,1)',
    ]) {
      final line = LyricDocument.parse(source).lines.single;
      expect(line.text, 'AB', reason: source);
      expect(line.words!.map((word) => word.text), ['A', 'B'], reason: source);
    }
  });

  test('LRC line records preserve repeated timestamps and lyric spacing', () {
    final (:durations, :text) = LrcParser.extractLine('[00:01][00:03] A')!;
    expect(durations, [const Duration(seconds: 1), const Duration(seconds: 3)]);
    expect(text, ' A');
  });

  test('QRC line and word markers return named start and duration records', () {
    final parser = QrcParser();
    const timing = (
      start: Duration(seconds: 1),
      duration: Duration(milliseconds: 500),
    );
    expect(parser.extractTime('[1000,500]'), timing);
    expect(parser.extractTime('(1000,500)'), timing);
    expect(() => parser.extractTime('invalid'), throwsFormatException);
    expect(() => parser.extractTime('($limit,1)'), throwsFormatException);
  });

  test('QRC calls extractTime once per selected header and word', () {
    const row = '[1000,500]A(1000,250)B(1250,250)';
    const xml = '<QrcInfos><Lyric_1 LyricContent="[0,1]X($limit,1)"/>'
        '<Lyric_2 LyricContent="$row"/>'
        '<Lyric_3 LyricContent="[0,1]Y(0,1)"/></QrcInfos>';
    for (final source in [row, xml]) {
      final parser = _ShiftedQrcParser();
      expect(parser.canParse(source), isTrue);
      expect(parser.markers, isEmpty);
      final line = LyricParser.autoDetect(source,
              parsers: [parser], translationLyric: '[00:01.10]OK')
          .lines
          .single;
      expect(parser.markers, ['[1000,500]', '(1000,250)', '(1250,250)']);
      expect(line.start.inMilliseconds, 1100);
      expect(line.end!.inMilliseconds, 1650);
      expect(line.translation, 'OK');
      expect(line.words!.map((w) => w.start.inMilliseconds), [1100, 1350]);
      expect(line.words!.map((w) => w.end!.inMilliseconds), [1400, 1650]);
    }
  });

  test('YRC filters overflowing credit times and keeps fractional credits', () {
    final lines = LyricDocument.parse(
      '{"t":$wraps,"c":[{"tx":"bad"}]}\n'
      '{"t":-$wraps,"c":[{"tx":"bad"}]}\n'
      '{"t":330.5,"c":[{"tx":"credit"}]}\n'
      '[1000,500](1000,500,0)A',
    ).lines;
    expect(lines.map((line) => line.text), ['credit', 'A']);
    expect(lines.first.start.inMilliseconds, 330);
  });

  test('KRC still counts an overflowing header for embedded translations', () {
    final language = base64Encode(utf8
        .encode('{"content":[{"type":1,"lyricContent":[["bad"],["OK"]]}]}'));
    final line = LyricDocument.parse(
      '[language:$language]\n[$wraps,1]<0,1,0>X\n[1000,500]<0,500,0>A',
    ).lines.single;
    expect(line.translation, 'OK');
  });

  test('endpoints exactly at the limit and zero durations remain valid', () {
    for (final source in [
      '[${limit - 1},1]A($limit,0)',
      '[${limit - 1},1]($limit,0,0)A',
      '[${limit - 1},1]<1,0,0>A',
      '[1]A($limit,0)',
      '[type:LyricifyLines]\n[${limit - 1},$limit]A',
    ]) {
      final line = LyricDocument.parse(source).lines.single;
      expect(line.end!.inMilliseconds, limit, reason: source);
      if (line.words != null) {
        expect(line.words!.single.end!.inMilliseconds, limit, reason: source);
      }
    }
  });
}
