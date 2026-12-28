import 'dart:convert';

import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('KRC detection requires an angle-bracket word marker after the header',
      () {
    final parser = KrcParser();
    expect(parser.canParse('\uFEFF[1200,500]<0,500,0>甲'), isTrue);
    for (final other in [
      '[1200,500]A(1200,500)',
      '[1200,500](1200,500,0)A',
      '[1200,500]A',
      '[1200,500]\n<0,500,0>A',
      '[00:01.20]<00:01.20>A',
      '[2]A(1200,500)',
      '[ti:<0,500,0>A]',
    ]) {
      expect(parser.canParse(other), isFalse, reason: other);
    }
  });

  test('KRC auto-detection keeps spaces and converts relative word offsets',
      () {
    const source = '\uFEFF[ti:Title]\r\n[offset:-80]\r'
        '[10000,2000]<100,350,0> A <700,200,1><B> (1,2,3) \r\n';
    for (final parser in <LyricParser?>[null, KrcParser()]) {
      final document = LyricDocument.parse(source, parser: parser);
      expect(document.title, 'Title');
      expect(document.offset.inMilliseconds, -80);
      final line = document.lines.single;
      expect(line.start.inMilliseconds, 10000);
      expect(line.end!.inMilliseconds, 12000);
      expect(line.text, ' A <B> (1,2,3) ');
      final words = line.words!;
      expect(words.map((word) => word.text), [' A ', '<B> (1,2,3) ']);
      expect(words.map((word) => word.start.inMilliseconds), [10100, 10700]);
      expect(words.map((word) => word.end!.inMilliseconds), [10450, 10900]);
    }
  });

  test('KRC matches embedded translations before sorting and prefers LRC', () {
    final language = base64Encode(utf8.encode(jsonEncode({
      'content': [
        {
          'type': 0,
          'lyricContent': [
            ['B'],
            ['A']
          ],
        },
        {
          'type': 1,
          'lyricContent': [
            [' 乙 '],
            ['甲'],
            [''],
            ['丙'],
            [' // \t'],
            ['\u3000'],
            [' 丁 ']
          ],
        },
      ],
    })));
    final lines = LyricDocument.parse(
      '[language:$language]\n'
      '[2000,500]<0,500,0>B\n'
      '[1000,500]<0,500,0>A\n'
      '[2500,500]\n'
      '[3000,500]<0,500,0>C\n'
      '[4000,500]<0,500,0>D\n'
      '[5000,500]<0,500,0>E\n'
      '[6000,500]<0,500,0>F\n'
      '[7000,500]<0,500,0>G',
      translation: '[00:01.005]外部译文\n[00:02]//',
    ).lines;
    expect(lines.map((line) => line.text), ['A', 'B', 'C', 'D', 'E', 'F', 'G']);
    expect(lines.map((line) => line.translation),
        ['外部译文', ' 乙 ', '丙', null, null, ' 丁 ', null]);
  });

  test('KRC keeps valid lines despite malformed timing and language tags', () {
    for (final language in ['!', 'W10=', 'eyJjb250ZW50IjoxfQ==']) {
      final line = KrcParser()
          .parse(
            '[language:$language]\n'
            '[0,200]<broken>bad\n'
            '[500,200] <0,200,0>OK\n'
            '[1000,200]<9999999999999999999999999,200,0>bad',
          )
          .lines
          .single;
      expect(line.text, 'OK');
      expect(line.translation, isNull);
    }
  });

  test('oversized KRC times do not compete with a valid format', () {
    const large = '9999999999999999999999999';
    const invalid = '[$large,500]<0,500,0>X\n'
        '[1000,500]<$large,500,0>Y';
    expect(KrcParser().canParse(invalid), isFalse);
    expect(KrcParser().parse(invalid).lines, isEmpty);
    final doc = LyricDocument.parse('$invalid\n[2000,500]A(2000,500)');
    expect(doc.lines.single.text, 'A');
  });
}
