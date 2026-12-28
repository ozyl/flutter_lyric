import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric/src/model/lyric_gap.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Inline LRC timestamps', () {
    test('mixed inline lyrics retain wide minutes and long fractions', () {
      const source = '[00:01]A<00:02>B\n[00:03.1234567]C\n'
          '[0000:04.1234]D\n[1000:05:123456789]E<1000:06.9876543>F';
      for (final parser in <LyricParser?>[
        null,
        LyricParser.withTtml(),
        EnhancedLrcParser(),
      ]) {
        final lines = LyricDocument.parse(source, parser: parser).lines;
        expect(lines.map((line) => line.text), ['AB', 'C', 'D', 'EF']);
        expect(lines[0].words!.last.end!.inMicroseconds, 3123456);
        expect(lines[1].start.inMicroseconds, 3123456);
        expect(lines[2].start.inMicroseconds, 4123400);
        expect(lines[3].start.inMicroseconds, 60005123456);
        expect(lines[3].words!.last.start.inMicroseconds, 60006987654);
      }
    });

    test('ordinary LRC retains millisecond precision for long fractions', () {
      const source = '[0000:03.1234567]A\n[1000:05:123456789]B';
      final lines = LyricDocument.parse(source).lines;
      expect(lines.map((line) => line.text), ['A', 'B']);
      expect(lines.map((line) => line.start.inMicroseconds),
          [3123000, 60005123000]);
    });

    test('invalid minute values do not hide valid LRC rows', () {
      const huge = '[99999999999999999999999999:00]';
      const overflow = '[150119987:34.741]';
      const source = '[00:01]A\n${huge}bad\n${overflow}bad\n[00:02]B';
      for (final parser in <LyricParser?>[
        null,
        LyricParser.withTtml(),
        LrcParser(),
        EnhancedLrcParser(),
      ]) {
        final lines = LyricDocument.parse(source, parser: parser).lines;
        expect(lines.map((line) => line.text), ['A', 'B']);
      }
      expect(LrcParser.extractLine(huge), isNull);
      expect(LrcParser().canParse(overflow), isFalse);
    });

    test('external LRC skips overflowing timestamps without losing matches',
        () {
      const translation = '[99999999999999999999999999:00]bad\n'
          '[0000:03.1234567]译文';
      for (final source in ['[00:03.1234567]A', '[00:03.1234567]A<00:04>']) {
        final lines =
            LyricDocument.parse(source, translation: translation).lines;
        expect(lines.single.translation, '译文');
      }
    });

    test('out-of-range markers in text cannot select an inline format', () {
      const text = 'A<99999999999999999999999999:00>B[150119987:34.741]';
      const source = '[00:01]$text';
      expect(EnhancedLrcParser().canParse(source), isFalse);
      expect(EslrcParser().canParse(source), isFalse);
      expect(LyricDocument.parse(source).lines.single.text, text);
      expect(LyricDocument.parse('$source<00:02>').lines.single.text, text);
      expect(LyricDocument.parse('').lines, isEmpty);
    });

    test('shifting a repeated chorus cannot overflow the last word', () {
      const source = '[00:00][150119987:34.740991]A<00:01>B<00:02>';
      final lines = LyricDocument.parse(source).lines;
      expect(lines.map((line) => line.text), ['AB', 'AB']);
      expect(lines.last.start.inMicroseconds, 9007199254740991);
      expect(lines.last.end, isNull);
      expect(lines.last.words!.single.end, isNull);
    });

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

    for (final stamp in ['<00:03>', '[00:03]']) {
      test('a word at the closing $stamp cannot consume the interlude', () {
        final doc = LyricDocument.parse('[00:01]A${stamp}B$stamp\n[00:10]C');
        final line = doc.lines.first;
        expect(line.text, 'AB');
        expect(line.end, const Duration(seconds: 3));
        final word = line.words!.single;
        expect(word.text, 'AB');
        expect(word.start, const Duration(seconds: 1));
        expect(word.end, line.end);
        final gap = LyricGapTimeline(doc)
            .at(const Duration(seconds: 8), const LyricCountdown());
        expect(gap?.start, const Duration(seconds: 3));
        expect(gap?.end, const Duration(seconds: 10));
      });
    }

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

    test('spaces between leading timestamps work in plain and inline LRC', () {
      const repeated = '  [00:01] \t[00:04] A ';
      expect(EslrcParser().canParse(repeated), isFalse);
      for (final suffix in ['', '\n[00:05]B[00:06]C']) {
        final lines = LyricDocument.parse('$repeated$suffix').lines;
        expect(lines.take(2).map((l) => l.start.inSeconds), [1, 4]);
        expect(lines.take(2).map((l) => l.text), [' A ', ' A ']);
        expect(lines.take(2).map((l) => l.words), [null, null]);
      }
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

    test('a single untimed note cannot merge simultaneous LRC vocals', () {
      for (final input in [
        '[00:01]A\n[00:01]B\n[00:02]C\n间奏备注\n[00:03]D',
        '[00:01]A\nNote\n[00:02]B\n[00:03]C\n[00:02.000]D',
        '[00:01][00:03]A\n[00:02]B\nNote\n[00:03]C',
        '[00:01]A\n[00:01]B\nNote\n[00:02]\n[00:03]C',
      ]) {
        expect(SplParser().canParse(input), isFalse, reason: input);
        final plain = LrcParser().parse(input).lines;
        for (final parser in <LyricParser?>[null, LyricParser.withTtml()]) {
          final rows = LyricDocument.parse(input, parser: parser).lines;
          expect(rows.map((r) => r.text), plain.map((r) => r.text));
          expect(rows.map((r) => r.start), plain.map((r) => r.start));
          expect(rows.map((r) => r.translation), everyElement(isNull));
        }
      }
    });

    test('timed placeholders cannot start or confirm SPL translations', () {
      const lyrics = '[00:01]A\n[00:01]B\n';
      void check(String tail, List<String> texts, List<int> seconds) {
        final input = lyrics + tail;
        expect(SplParser().canParse(input), isFalse, reason: tail);
        for (final parser in <LyricParser?>[null, LyricParser.withTtml()]) {
          final lines = LyricDocument.parse(input, parser: parser).lines;
          expect(lines.map((line) => line.text), ['A', 'B', ...texts]);
          expect(lines.map((line) => line.start.inSeconds), [1, 1, ...seconds]);
          expect(lines.map((line) => line.translation), everyElement(isNull));
        }
      }

      check('footer\n[00:02]//', ['//'], [2]);
      check('footer\n[00:02][00:03] // \t', [' // \t', ' // \t'], [2, 3]);
      check('[00:02]//\nfooter\n[00:03]C', ['//', 'C'], [2, 3]);
      check('footer\n[00:02]//[00:03]', ['//'], [2]);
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
    test('independent translation blocks still identify SPL with duplicates',
        () {
      for (final input in [
        '[00:01]A\n甲\n[00:02]B\n乙\n[00:03]C\n[00:03]丙',
        '[00:01]A\n[00:01]甲\n[00:02]B\n乙\n[00:03]C\n丙',
      ]) {
        expect(SplParser().canParse(input), isTrue, reason: input);
        for (final parser in <LyricParser?>[null, LyricParser.withTtml()]) {
          final lines = LyricDocument.parse(input, parser: parser).lines;
          expect(lines.map((r) => r.text), ['A', 'B', 'C']);
          expect(lines.map((r) => r.translation), ['甲', '乙', '丙']);
        }
      }
    });

    test('explicit SPL, mixed timestamps and single-digit seconds still merge',
        () {
      const rows = '[00:01]A\n[00:01]甲\n[00:02]B\n乙\n';
      final explicit = SplParser().parse('${rows}[00:03]C').lines;
      expect(explicit.map((r) => r.translation), ['甲', '乙', null]);
      for (final tail in ['[0:3]C', '[00:03]<00:03>C[00:04]']) {
        expect(SplParser().canParse(rows + tail), isTrue);
        final lines = LyricDocument.parse(rows + tail).lines;
        expect(lines.map((r) => r.translation), ['甲', '乙', null]);
      }
    });

    test('a single translation still works for distinct lyric starts', () {
      for (final source in [
        '[00:01]A\n甲\n[00:02]B',
        '[00:01]A[00:02]\n甲\n[00:02]B',
        '[00:01]A\n甲\n[00:02]//\n[00:02]B',
      ]) {
        expect(SplParser().canParse(source), isTrue, reason: source);
        final lines = LyricDocument.parse(source).lines;
        expect(lines.map((r) => r.text), ['A', 'B']);
        expect(lines.first.translation, '甲');
      }
    });

    test('a separate end belongs to its lyric even when vocals overlap', () {
      for (final ending in ['[0:6]', '\n[0:6]', '\nTranslation\n[0:6]']) {
        final doc =
            LyricDocument.parse('[0:1]A[0:4]B$ending\n[0:2]C[0:3]\n[0:12]D');
        final lead = doc.lines.first;
        expect(lead.end, const Duration(seconds: 6));
        expect(lead.words!.map((w) => w.start.inSeconds), [1, 4]);
        expect(lead.words!.map((w) => w.end!.inSeconds), [4, 6]);
        final gap = LyricGapTimeline(doc).gaps.last;
        expect(gap.start, lead.end);
        expect(gap.end, const Duration(seconds: 12));
      }
    });

    test('a separate end cannot truncate a different line', () {
      final lines =
          SplParser().parse('[0:1]A\n[0:6]\n[0:2]B\n[0:8]C[0:9]\n[0:12]').lines;
      expect(lines.map((line) => line.end!.inSeconds), [6, 8, 9]);
    });

    test('the end of a nonadjacent translation leaves vocal timing intact', () {
      const prefix = '[0:1]A\n[0:2]B[0:4]D\n[0:1]X';
      const suffix = '[0:10]C';
      for (final separator in ['', '\n']) {
        final source = '$prefix$separator[0:6]\n$suffix';
        for (final parser in <LyricParser?>[null, SplParser()]) {
          final document = LyricDocument.parse(source, parser: parser);
          final lines = document.lines;
          expect(lines.map((line) => line.text), ['A', 'BD', 'C']);
          expect(lines.first.translation, 'X');
          expect(lines.first.end, const Duration(seconds: 2));
          final line = lines[1];
          expect(line.end, const Duration(seconds: 10), reason: source);
          expect(line.words!.last.end, line.end);
          expect(
              LyricGapTimeline(document)
                  .at(const Duration(seconds: 8), const LyricCountdown()),
              isNull);
        }
      }
    });

    test('only standalone LX Music containers preserve translation adjacency',
        () {
      for (final payload in [
        'lrc:QQ==',
        'TLRC:a+/b,other:A,rlrc:Zg',
        'awlrc:abc=',
        'rlrc:X',
      ]) {
        final doc = LyricDocument.parse(
            '[00:01]A\n [AwLrC:$payload] \nTranslation\n[00:02]B');
        expect(doc.lines.first.translation, 'Translation');
        expect(doc.tags, isEmpty);
      }
      for (final payload in [
        'nope',
        'other:QQ==',
        'lrc:',
        'lrc:A===',
        'tlrc:==',
        'lrc:A,B',
        'rlrc:A,',
        'awlrc:A,other:?',
        'lrc:A=B',
      ]) {
        final source = '[00:01]A\n[00:01]B\n[awlrc:$payload]\nFooter\n[00:02]C';
        final doc = LyricDocument.parse(source);
        expect(doc.lines.map((line) => line.text), ['A', 'B', 'C']);
        expect(doc.tags['awlrc'], payload);
        final spl = SplParser().parse(source);
        expect(spl.tags['awlrc'], payload);
        expect(spl.lines.first.translation, 'B');
      }
      final timed = SplParser().parse('[0:1][awlrc:lrc:QQ==]');
      expect(timed.lines.single.text, '[awlrc:lrc:QQ==]');
    });

    test('a lone SPL end stamp closes the line without adding word timing', () {
      for (final ending in ['[0:3]', '\n[0:3]']) {
        final doc = LyricDocument.parse('[0:1]AB$ending\n[0:10]C');
        expect(doc.lines.map((line) => line.text), ['AB', 'C']);
        final line = doc.lines.first;
        expect(line.start, const Duration(seconds: 1));
        expect(line.end, const Duration(seconds: 3));
        expect(line.words, isNull);
        final gap = LyricGapTimeline(doc)
            .at(const Duration(seconds: 8), const LyricCountdown());
        expect(gap?.start, const Duration(seconds: 3));
        expect(gap?.end, const Duration(seconds: 10));

        final repeated =
            SplParser().parse('[0:1][0:10]AB$ending\n[0:12]C').lines[1];
        expect(repeated.end, const Duration(seconds: 12));
        expect(repeated.words, isNull);
      }
    });

    test('SPL ignores word starts outside inline, separate and implicit ends',
        () {
      for (final ending in ['\n[0:3]\n[0:9]C', '[0:3]\n[0:9]C', '\n[0:3]C']) {
        for (final row in ['[0:1]A[0:5]B', '[0:1]<0:5>AB', '[0:1]A[0:3]B']) {
          final lines = LyricDocument.parse(row + ending).lines;
          expect(lines.map((line) => line.text), ['AB', 'C']);
          expect(lines.first.end, const Duration(seconds: 3));
          final word = lines.first.words!.single;
          expect(word.text, 'AB');
          expect(word.start, const Duration(seconds: 1));
          expect(word.end, const Duration(seconds: 3));
        }
        final line =
            SplParser().parse('[0:1]A[0:2]B[0:5] [0:6]D$ending').lines.first;
        expect(line.text, 'AB D');
        expect(line.words!.map((w) => w.text), ['A', 'B D']);
        expect(line.words!.map((w) => w.start.inSeconds), [1, 2]);
        expect(line.words!.map((w) => w.end!.inSeconds), [2, 3]);
        final recovered =
            SplParser().parse('[0:1]A[0:5]B[0:2]D$ending').lines.first;
        expect(recovered.words!.map((w) => w.text), ['AB', 'D']);
        expect(recovered.words!.map((w) => w.start.inSeconds), [1, 2]);
        expect(recovered.words!.map((w) => w.end!.inSeconds), [2, 3]);
      }
    });

    test('SPL repeats absolute word times without shifting invalid markers',
        () {
      const source = '[0:1][0:11]A[0:2]B[0:3]\n[0:20]C';
      for (final parser in <LyricParser?>[null, SplParser()]) {
        final lines = LyricDocument.parse(source, parser: parser).lines;
        expect(lines.map((line) => line.text), ['AB', 'AB', 'C']);
        expect(lines.map((line) => line.start.inSeconds), [1, 11, 20]);
        expect(lines.first.words!.map((w) => w.start.inSeconds), [1, 2]);
        expect(lines.first.end, const Duration(seconds: 3));
        expect(lines[1].end, const Duration(seconds: 20));
        final word = lines[1].words!.single;
        expect(word.text, 'AB');
        expect(word.start, const Duration(seconds: 11));
        expect(word.end, const Duration(seconds: 20));
      }
      final repeated =
          SplParser().parse('[0:1][0:11]A<0:12>B[0:13]').lines.last;
      expect(repeated.words!.map((w) => w.start.inSeconds), [11, 12]);
      expect(repeated.end, const Duration(seconds: 13));
    });

    test('a later lyric confirms SPL across timed placeholders', () {
      const source = '[00:01]A\n甲\n[00:02] // \n[00:03]B';
      expect(SplParser().canParse(source), isTrue);
      for (final parser in <LyricParser?>[null, LyricParser.withTtml()]) {
        final lines = LyricDocument.parse(source, parser: parser).lines;
        expect(lines.map((line) => line.text), ['A', 'B']);
        expect(lines.first.translation, '甲');
        expect(lines.first.end, const Duration(seconds: 3));
      }
    });

    test('an explicit SPL parser keeps translations on the final lyric', () {
      const input = '[00:01]A\n[00:02]B\n乙\n[00:05]';
      expect(SplParser().canParse(input), isFalse);
      final lines = LyricDocument.parse(input, parser: SplParser()).lines;
      expect(lines.last.translation, '乙');
      expect(lines.last.end, const Duration(seconds: 5));
    });

    test('SPL keeps bracketed text in untimed translations', () {
      const translation = ' [Quietly] Hello \nSecond line';
      const source = '[00:01]A\n$translation\n[00:04]B';
      expect(SplParser().canParse(source), isTrue);
      for (final parser in <LyricParser?>[
        null,
        SplParser(),
        LyricParser.withTtml(),
      ]) {
        final lines = LyricDocument.parse(source, parser: parser).lines;
        expect(lines.map((line) => line.text), ['A', 'B']);
        expect(lines.map((line) => line.translation), [translation, null]);
      }
    });

    test('metadata and overflowing clocks still break translation adjacency',
        () {
      for (final separator in ['[ar:Artist]', '[999999999999:00]bad']) {
        final source = '[00:01]A\n$separator\nTranslation\n[00:04]B';
        expect(SplParser().canParse(source), isFalse, reason: separator);
        final lines = LyricDocument.parse(source, parser: SplParser()).lines;
        expect(lines.map((line) => line.translation), [null, null]);
      }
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

    test('SPL skips padded placeholders among same-time translations', () {
      final lines = LyricDocument.parse(
        '[0:1]A\n[0:1] // \t\n[0:2]B\n[0:2] 乙 \n[0:2]//\n[0:2]丙',
      ).lines;
      expect(lines.map((line) => line.text), ['A', 'B']);
      expect(lines.map((line) => line.translation), [null, ' 乙 \n丙']);
    });

    test('SPL placeholders cannot become lyrics or close the previous line',
        () {
      const source = '[0:1]A\n[0:1.5]//\n[0:2] // \n[0:2]B\n[0:2]乙\n[0:4]';
      for (final parser in <LyricParser?>[null, SplParser()]) {
        final lines = LyricDocument.parse(source, parser: parser).lines;
        expect(lines.map((line) => line.text), ['A', 'B']);
        expect(lines.map((line) => line.translation), [null, '乙']);
        expect(lines.map((line) => line.end!.inSeconds), [2, 4]);
      }
      expect(LyricDocument.parse('[00:01]//').lines.single.text, '//');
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
      expect(lines.map((l) => l.end?.inSeconds), [2, null]);
      expect(lines.first.translation, '甲');
    });
  });
}
