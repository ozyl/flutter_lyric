import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric/src/model/lyric_gap.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LysParser', () {
    test('uses absolute syllable starts and preserves spaces and gaps', () {
      const input = '\uFEFF[ti:Test]\r\n[offset:-25]\r\n'
          '[8] (echo) (1005,200)B(1400,300)\r\n[0]C(2000,500)';
      expect(LysParser().canParse(input), isTrue);
      final document = LyricDocument.parse(
        input,
        translation: '[00:01]甲\r\n[00:02]//',
      );
      expect(document.title, 'Test');
      expect(document.offset.inMilliseconds, -25);
      expect(document.lines.map((line) => line.text), [' (echo) B', 'C']);
      final first = document.lines.first;
      expect(first.start.inMilliseconds, 1005);
      expect(first.end!.inMilliseconds, 1700);
      expect(first.words!.map((word) => word.text), [' (echo) ', 'B']);
      expect(first.words!.first.end!.inMilliseconds, 1205);
      expect(first.words!.last.start.inMilliseconds, 1400);
      expect(first.translation, '甲');
      expect(document.lines.last.translation, isNull);
    });

    test('uses the earliest syllable for timing and translation in text order',
        () {
      final line = LyricDocument.parse(
        '[2]A(3000,1000)B(1000,500)C(2000,500)',
        translation: '[00:01]Early\n[00:03]Late',
      ).lines.single;
      expect(line.start, const Duration(seconds: 1));
      expect(line.end, const Duration(seconds: 4));
      expect(line.translation, 'Early');
      expect(line.text, 'ABC');
      expect(line.words!.map((word) => word.text), ['A', 'B', 'C']);
      expect(line.words!.map((word) => word.start.inSeconds), [3, 1, 2]);
    });

    test('a long overlapping syllable keeps the countdown hidden', () {
      final doc =
          LyricDocument.parse('[2]A(0,8000)B(1000,1000)\n[2]C(9000,2000)');
      final line = doc.lines.first;
      expect(line.words!.map((word) => word.end!.inSeconds), [8, 2]);
      expect(line.end, const Duration(seconds: 8));
      expect(
          LyricGapTimeline(doc)
              .at(const Duration(seconds: 7), const LyricCountdown()),
          isNull);
    });

    test('requires a property and a timestamp on the same line', () {
      final parser = LysParser();
      expect(parser.canParse('[0]Title\n[100,500]A(100,500)'), isFalse);
      expect(parser.canParse('[00:01]A(1000,500)'), isFalse);
      expect(parser.canParse('[9]A(1000,500)'), isFalse);
      expect(parser.canParse('\uFEFF[0]A(0,500)'), isTrue);
      final document = parser.parse('[0]untimed\r[4]A(0,500)\r[5]B(500,100)');
      expect(document.lines.map((line) => line.text), ['A', 'B']);
      expect(document.lines.first.start, Duration.zero);
      expect(document.lines.last.end!.inMilliseconds, 600);
    });
  });

  group('LylParser', () {
    test('type tag selects absolute intervals even with QRC-like text', () {
      const input = '\uFEFF[type:LyricifyLines]\r[ar:Artist]\r'
          '[1500,2600] A(1500,1100) \r[100,400]B';
      expect(LylParser().canParse(input), isTrue);
      final document = LyricDocument.parse(input, translation: '[00:01.50]甲');
      expect(document.artist, 'Artist');
      expect(document.lines.map((line) => line.text), ['B', ' A(1500,1100) ']);
      final last = document.lines.last;
      expect(last.start.inMilliseconds, 1500);
      expect(last.end!.inMilliseconds, 2600);
      expect(last.translation, '甲');
      expect(last.words, isNull);
    });

    test('untagged lines require explicit selection to avoid broken QRC', () {
      const input = '[1000,1500]A';
      expect(LylParser().canParse(input), isFalse);
      expect(LyricDocument.parse(input).lines, isEmpty);
      final line = LyricDocument.parse(input, parser: LylParser()).lines.single;
      expect(line.text, 'A');
      expect(line.end!.inMilliseconds, 1500);
    });

    test('ignores invalid ranges without dropping surrounding lines', () {
      const input = '[type:LyricifyLines]\n[0,500]A\n[700,200]X\n'
          '[broken]\n[800,800]Y\n[900,1300]B';
      final document = LyricDocument.parse(input);
      expect(document.lines.map((line) => line.text), ['A', 'B']);
    });
  });
}
