import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Inline LRC timestamps', () {
    test('A2 keeps the line start separate from a delayed first word', () {
      const source = '\uFEFF[ti:Test]\r[offset:-30]\r\n'
          '[00:10]<00:10.25> A <00:10:75>B<00:12>\r\n'
          '[00:14]plain';
      expect(EnhancedLrcParser().canParse(source), isTrue);
      expect(EslrcParser().canParse(source), isFalse);
      for (final parser in <LyricParser?>[null, EnhancedLrcParser()]) {
        final doc = LyricDocument.parse(source,
            parser: parser, translation: '[00:10]译文\n[00:14]//');
        expect(doc.title, 'Test');
        expect(doc.offset.inMilliseconds, -30);
        expect(doc.lines, hasLength(2));
        expect(doc.lines.last.words, isNull);
        final line = doc.lines.first;
        expect(line.start.inMilliseconds, 10000);
        expect(line.end!.inMilliseconds, 12000);
        expect(line.text, ' A B');
        expect(line.translation, '译文');
        final words = line.words!;
        expect(words.map((w) => w.text), [' A ', 'B']);
        expect(words.map((w) => w.start.inMilliseconds), [10250, 10750]);
        expect(words.map((w) => w.end!.inMilliseconds), [10750, 12000]);
      }
    });

    test('ESLRC separates words without duplicating the line', () {
      const input = '[00:01]你[00:01.5]好[00:02]';
      expect(EslrcParser().canParse(input), isTrue);
      expect(EnhancedLrcParser().canParse(input), isFalse);
      final line = LyricDocument.parse(input).lines.single;
      expect(line.text, '你好');
      expect(line.end!.inMilliseconds, 2000);
      expect(line.words!.map((w) => w.text), ['你', '好']);
      expect(line.words!.last.start.inMilliseconds, 1500);
      expect(line.words!.last.end!.inMilliseconds, 2000);
    });

    test('untagged final word ends at the next later start when known', () {
      final lines = LyricDocument.parse(
        '[00:05]C<00:05.5>D\n[00:01]<00:01>A<00:02>B\n[00:01]Echo',
      ).lines;
      expect(lines.map((l) => l.text), ['AB', 'Echo', 'CD']);
      expect(lines.first.words!.last.end!.inSeconds, 5);
      expect(lines.last.words!.last.end, isNull);
      expect(lines.last.end, isNull);
    });

    test('leading timestamps repeat even in a file containing ESLRC', () {
      const repeated = '[00:01][00:03]A';
      expect(EslrcParser().canParse(repeated), isFalse);
      final lines = LyricDocument.parse(
        '$repeated\n[00:02]B[00:02.50]C[00:03]',
      ).lines;
      expect(lines.map((l) => l.text), ['A', 'BC', 'A']);
      expect(lines.first.words, isNull);
      expect(lines.last.words, isNull);
    });

    test('whitespace between leading stamps still repeats the lyric', () {
      final lines = LyricDocument.parse(
        '[00:01] [00:03]A\n[00:05]<00:05>B<00:06>',
      ).lines;
      expect(lines.map((line) => line.start.inSeconds), [1, 3, 5]);
      expect(lines.map((line) => line.text), ['A', 'A', 'B']);
      expect(lines.first.words, isNull);
      expect(lines[1].words, isNull);

      final timed = LyricDocument.parse(
        '[00:01]\t[00:11] A [00:02]B [00:03]',
      ).lines;
      expect(timed.map((line) => line.text), [' A B ', ' A B ']);
      expect(timed.last.words!.map((word) => word.start.inSeconds), [11, 12]);
      expect(timed.last.end!.inSeconds, 13);
    });

    test('indentation and comments are not SPL translation signals', () {
      const input = '[00:01]A\n [00:02]B\n  //comment\n[00:02]C';
      expect(SplParser().canParse(input), isFalse);
      expect(LyricDocument.parse(input).lines.map((l) => l.text.trim()),
          ['A', 'B', 'C']);
    });

    test('an untimed footer preserves duplicate LRC rows and interludes', () {
      const lyrics = '[00:01]A\n[00:01]B\n[00:02]\n[00:03]C\n';
      for (final footer in ['---', 'Credits by Studio\nMore credits\n']) {
        final input = lyrics + footer;
        expect(SplParser().canParse(input), isFalse);
        for (final parser in <LyricParser?>[null, LyricParser.withTtml()]) {
          final lines = LyricDocument.parse(input, parser: parser).lines;
          expect(lines.map((line) => line.text), ['A', 'B', '', 'C']);
          expect(lines.map((line) => line.start.inSeconds), [1, 1, 2, 3]);
          expect(lines.map((line) => line.translation), everyElement(isNull));
        }
      }
    });

    test('repeated choruses shift word times and ignore trailing padding', () {
      final lines = LyricDocument.parse(
        '[00:01][00:11]A<00:02>B<00:03>  \n[00:17]C',
      ).lines;
      expect(lines.first.text, 'AB  ');
      expect(lines.first.words, hasLength(2));
      expect(lines.first.end!.inSeconds, 3);
      expect(lines[1].words!.map((w) => w.start.inSeconds), [11, 12]);
      expect(lines[1].end!.inSeconds, 13);
    });

    test('invalid or literal markup does not start another word', () {
      final line = LyricDocument.parse(
        '[00:01]A<00:02>B<00:01.5>C<00:04>D<02> [x]<00:03>',
      ).lines.single;
      expect(line.text, 'ABCD<02> [x]');
      expect(line.words!.map((w) => w.text), ['A', 'BCD<02> [x]']);
      expect(line.words!.last.end!.inSeconds, 3);
    });
  });

  group('Salt Player Lyrics', () {
    test('an explicit SPL parser keeps translations on the final lyric', () {
      const input = '[00:01]A\n[00:02]B\n乙\n[00:05]';
      expect(SplParser().canParse(input), isFalse);
      final lines = LyricDocument.parse(input, parser: SplParser()).lines;
      expect(lines.last.translation, '乙');
      expect(lines.last.end, const Duration(seconds: 5));
    });

    test('mixed markers, single-digit seconds and multi-line translations', () {
      const source = '[ar:Artist]\n'
          '[0:1.000001]<0:1.250001>Hi <0:1.75>there[0:2]\n'
          '[awlrc:lrc:SGVsbG8=]\n你好\nこんにちは\n'
          '[0:3]Next\n[0:3]下一句';
      expect(SplParser().canParse(source), isTrue);
      final doc = LyricDocument.parse(source);
      expect(doc.artist, 'Artist');
      expect(doc.tags.containsKey('awlrc'), isFalse);
      expect(doc.lines, hasLength(2));
      final line = doc.lines.first;
      expect(line.start.inMicroseconds, 1000001);
      expect(line.end!.inSeconds, 2);
      expect(line.words!.first.start.inMicroseconds, 1250001);
      expect(line.text, 'Hi there');
      expect(line.translation, '你好\nこんにちは');
      expect(doc.lines.last.translation, '下一句');
    });

    test('untimed translation follows each repeated line, external LRC wins',
        () {
      final lines = LyricDocument.parse(
        '[00:01][00:05]Hello\n你好\n[00:07]End',
        translation: '[00:01]外部',
      ).lines;
      expect(lines.map((l) => l.translation), ['外部', '你好', null]);
      expect(lines.first.end!.inSeconds, 5);
      expect(lines[1].end!.inSeconds, 7);
    });

    test('padded external placeholders leave embedded translations intact', () {
      final lines = LyricDocument.parse(
        '[00:01]A\n甲\n[00:02]B\n乙\n[00:03]C\n丙',
        translation: '[00:01] \t\n[00:02] // \t\n[00:03] 外部 ',
      ).lines;
      expect(lines.map((line) => line.translation), ['甲', '乙', ' 外部 ']);
    });

    test('SPL blank timestamps with padding never swallow the next lyric', () {
      const source = '[0:1]A\n[0:2] \t\n[0:2] B \n[0:2]乙\n[0:4]\u3000';
      for (final parser in <LyricParser?>[null, SplParser()]) {
        final lines = LyricDocument.parse(source, parser: parser).lines;
        expect(lines.map((line) => line.text), ['A', ' B ']);
        expect(lines.map((line) => line.end!.inSeconds), [2, 4]);
        expect(lines.last.translation, '乙');
      }
    });

    test('explicit SPL merges translations and uses empty timestamps as ends',
        () {
      const source = '[00:01]A\n[00:02]\n[00:02]B\n[00:01]甲\n[00:04]';
      final plain = LyricDocument.parse(source).lines;
      expect(plain.map((l) => l.text), ['A', '甲', '', 'B', '']);
      final lines = LyricDocument.parse(source, parser: SplParser()).lines;
      expect(lines.map((l) => l.text), ['A', 'B']);
      expect(lines.map((l) => l.end!.inSeconds), [2, 4]);
      expect(lines.first.translation, '甲');
    });
  });
}
