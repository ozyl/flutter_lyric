import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Lyric file boundaries', () {
    test('a leading BOM does not hide a single LRC timestamp', () {
      const source = '\uFEFF[00:00]A';
      expect(LrcParser().canParse(source), isTrue);
      expect(LyricDocument.parse(source).lines.single.text, 'A');
      expect(LrcParser().parse(source).lines.single.text, 'A');
    });

    test('LRC skips indentation and comments while preserving lyric spaces',
        () {
      const comments = '  // [00:02]ignored\r\n#[00:03]ignored';
      const source = '\uFEFF  [ti:Title]\r\n'
          '  [00:01] A \r\n$comments\r\n\t[00:04]B';
      expect(LrcParser().canParse(comments), isFalse);
      expect(LrcParser().canParse(source), isTrue);
      for (final parser in <LyricParser?>[null, LrcParser()]) {
        final doc = LyricDocument.parse(source,
            parser: parser, translation: '  [00:01] 甲 \n// [00:04]ignored');
        expect(doc.title, 'Title');
        expect(doc.lines.map((l) => l.text), [' A ', 'B']);
        expect(doc.lines.map((l) => l.translation), [' 甲 ', null]);
      }
    });

    test('explicit LRC keeps the old treatment of markers inside text', () {
      final lines = LrcParser().parse('[00:01] A [00:02]B<00:03>').lines;
      expect(lines.map((l) => l.start.inSeconds), [1, 2]);
      expect(lines.map((l) => l.text), [' A B<00:03>', ' A B<00:03>']);
    });

    test('CRLF preserves LRC spaces and skips translation placeholders', () {
      final lines = LyricDocument.parse(
        '[00:00] A \r\n[00:01]B\r\n',
        translation: '\uFEFF[00:00]//\r\n[00:01] 乙 \r\n',
      ).lines;
      expect(lines.map((line) => line.text), [' A ', 'B']);
      expect(lines.first.translation, isNull);
      expect(lines.last.translation, ' 乙 ');
    });

    test('LRC to QRC preserves BOM-prefixed tags and all line endings', () {
      for (final separator in ['\n', '\r\n', '\r']) {
        final source =
            ['\uFEFF[ti:Title]', '[00:01]A', '[00:02]B'].join(separator);
        final qrc = LrcToQrcUtil.convert(source,
            lastDuration: const Duration(milliseconds: 500));
        final doc = LyricDocument.parse(qrc);
        expect(doc.title, 'Title');
        expect(doc.lines.map((line) => line.text), ['A', 'B']);
        expect(doc.lines.map((line) => line.words!.single.end!.inMilliseconds),
            [2000, 2500]);
      }
    });

    test('YRC keeps both CRLF lines, word spacing and LRC translations', () {
      final lines = LyricDocument.parse(
        '\uFEFF[0,1000](0,1000,0) A \r\n[1000,1000](1000,1000,0)B\r\n',
        translation: '[00:00]甲\r\n[00:01]//\r\n',
      ).lines;
      expect(lines.map((line) => line.text), [' A ', 'B']);
      expect(lines.first.words!.single.text, ' A ');
      expect(lines.first.translation, '甲');
      expect(lines.last.translation, isNull);
      expect(lines.last.words!.single.end!.inMilliseconds, 2000);
    });

    test('single-line QRC XML uses the same content for detection and parsing',
        () {
      const source =
          '<Lyric_1 LyricType="1" LyricContent="[100,300]A(100,300)"/>';
      expect(QrcParser().canParse(source), isTrue);
      for (final parser in <LyricParser?>[null, QrcParser()]) {
        final line = LyricDocument.parse(source,
                parser: parser, translation: '[00:00.10]甲\r\n')
            .lines
            .single;
        expect(line.text, 'A');
        expect(line.start.inMilliseconds, 100);
        expect(line.end!.inMilliseconds, 400);
        expect(line.words!.single.text, 'A');
        expect(line.translation, '甲');
      }
    });

    test('QRC XML selects the first track with timed lyrics', () {
      for (final first in ['', '  ', '[ti:Credits]', '[100,300]Untimed']) {
        final source = '<QrcInfos>\n'
            '<Lyric_1 LyricContent="$first"/>\n'
            "<Lyric_2 LyricContent='[ti:Main]&#10;[100,300]A&amp;B(100,300)'/>\n"
            '<Lyric_3 LyricContent="[100,300]Other(100,300)"/>\n'
            '</QrcInfos>';
        expect(QrcParser().canParse(source), isTrue);
        for (final parser in <LyricParser?>[null, QrcParser()]) {
          final doc = LyricDocument.parse(source, parser: parser);
          expect(doc.title, 'Main');
          expect(doc.lines.single.text, 'A&B');
          expect(doc.lines.single.words!.single.start.inMilliseconds, 100);
        }
      }
    });

    test('QRC ignores commented tracks in detection and parsing', () {
      const disabled = '<!--\n<Lyric_1 LyricContent="[ti:Old]\n'
          '[100,300]Old(100,300)"/>\n-->';
      const empty = '<QrcInfos>$disabled</QrcInfos>';
      const source = '<QrcInfos>$disabled'
          '<Lyric_2 LyricContent="[100,300]&lt;!--New--&gt;(100,300)"/>'
          '</QrcInfos>';
      expect(QrcParser().canParse(empty), isFalse);
      for (final parser in <LyricParser?>[null, QrcParser()]) {
        expect(LyricDocument.parse(empty, parser: parser).lines, isEmpty);
        final doc = LyricDocument.parse(source, parser: parser);
        expect(doc.title, isEmpty);
        expect(doc.lines.single.text, '<!--New-->');
      }
    });

    test('untimed QRC XML keeps explicit metadata without matching by default',
        () {
      const source = '<QrcInfos><Lyric_1 LyricContent="[ti:Title]"/>'
          '<Lyric_2 LyricContent="[100,300]Untimed"/></QrcInfos>';
      final parser = QrcParser();
      expect(parser.canParse(source), isFalse);
      final doc = parser.parse(source);
      expect(doc.title, 'Title');
      expect(doc.lines, isEmpty);
    });

    test('QRC XML decodes entities before detecting and splitting rows', () {
      const source = '<Lyric_1 LyricContent="[ti:&quot;A&amp;B&quot;]&#10;'
          '[100,200]A&amp;B(100,200)&#xD;&#xA;'
          '[300,200]&lt;&apos;&#67;&#x1F600;&gt;(300,200)"/>';
      expect(QrcParser().canParse(source), isTrue);
      final doc = LyricDocument.parse(source);
      expect(doc.title, '"A&B"');
      expect(doc.lines.map((line) => line.text), ['A&B', "<'C😀>"]);
      expect(doc.lines.first.words!.single.text, 'A&B');
      expect(doc.lines.last.start.inMilliseconds, 300);
    });

    test('QRC preserves raw text and never expands a reference twice', () {
      const raw = '[100,200]A&amp;B&#10;(100,200)';
      expect(LyricDocument.parse(raw).lines.single.text, 'A&amp;B&#10;');
      const xml = '<Lyric_1 LyricContent="[100,200]'
          '&amp;#10;&#xD800;&#1114112;&unknown;(100,200)"/>';
      expect(QrcParser().parse(xml).lines.single.text,
          '&#10;&#xD800;&#1114112;&unknown;');
    });

    test('raw QRC detects the first timestamp after a BOM', () {
      const source = '\uFEFF[100,300] A (100,300)\r\n';
      final line = LyricDocument.parse(source).lines.single;
      expect(line.text, ' A ');
      expect(line.start.inMilliseconds, 100);
    });

    test('QRC reads only the quoted content, including CR-separated tags', () {
      const source = "\uFEFF<Lyric_1 LyricContent = '[ti:Title]\r"
          "[100,300]A(100,300)' LyricType=\"1\"/>";
      final document = LyricDocument.parse(source);
      expect(document.title, 'Title');
      expect(document.lines.single.text, 'A');
    });
  });

  group('QrcParser word boundaries', () {
    test('skips long untimed lines and tails without losing adjacent lyrics',
        () {
      final untimed = 'a' * 4000;
      final document = LyricDocument.parse(
        '[ti:Title]\n[100,300]A(100,300)$untimed\n'
        '[999999999999999999999999999999,1000]untimed\n'
        '[500,300]$untimed\n[900,400]$untimed(900,400)',
        translation: '[00:00.90]译文',
      );
      expect(document.title, 'Title');
      expect(document.lines.map((line) => line.text), ['A', untimed]);
      final last = document.lines.last;
      expect(last.start.inMilliseconds, 900);
      expect(last.end!.inMilliseconds, 1300);
      expect(last.words!.single.text, untimed);
      expect(last.translation, '译文');
    });

    test('keeps literal parentheses, spacing and empty timed words', () {
      final line = QrcParser()
          .parse('[100,600] (echo) (100,200)(300,100)尾声(400,300)')
          .lines
          .single;
      expect(line.text, ' (echo) 尾声');
      final words = line.words!;
      expect(words.map((word) => word.text), [' (echo) ', '', '尾声']);
      expect(words.map((word) => word.start.inMilliseconds), [100, 300, 400]);
      expect(words.map((word) => word.end!.inMilliseconds), [300, 400, 700]);
    });
  });

  group('LrcParser colon timestamp format', () {
    test('isMatch accepts dot and colon fractional separators', () {
      const dotFormat = '[00:00.00] 作词\n[00:00.29] 作曲';
      const colonFormat = '[00:00:58]「おはよ」\n[00:01:20]朝だって';

      expect(LrcParser().canParse(dotFormat), isTrue);
      expect(LrcParser().canParse(colonFormat), isTrue);
    });

    test('extractLine parses dot format timestamps', () {
      final line = LrcParser.extractLine('[00:00.29] 作曲');
      expect(line, isNotNull);
      expect(line!.durations.single.inMilliseconds, 290);
      expect(line.text, ' 作曲');
    });

    test('extractLine parses colon format timestamps (Netease)', () {
      final line = LrcParser.extractLine('[00:00:58]「おはよ」');
      expect(line, isNotNull);
      expect(line!.durations.single.inMilliseconds, 580);
      expect(line.text, '「おはよ」');
    });

    test('extractLine parses centiseconds with colon separator', () {
      final line = LrcParser.extractLine('[00:07:79]間に合いそうにない');
      expect(line, isNotNull);
      expect(line!.durations.single.inMilliseconds, 7790);
    });

    test('parseRaw handles mixed dot and colon lyrics', () {
      const lyric = '''
[00:00.00] 作词
[00:00:58]「おはよ」
[00:01:20]朝だって
[00:07:79]間に合いそうにない
''';
      final model = LrcParser().parse(lyric);
      expect(model.lines.length, 4);
      expect(model.lines[0].start.inMilliseconds, 0);
      expect(model.lines[1].start.inMilliseconds, 580);
      expect(model.lines[2].start.inMilliseconds, 1200);
      expect(model.lines[3].start.inMilliseconds, 7790);
    });

    test('parseRaw matches translation by colon timestamp', () {
      const mainLyric = '[00:00:58]「おはよ」';
      const translationLyric = '[00:00:58]「早上好」';

      final model = LrcParser().parse(
        mainLyric,
        translationLyric: translationLyric,
      );

      expect(model.lines.single.translation, '「早上好」');
    });
  });

  group('YrcParser', () {
    const yrcLine =
        '[54260,3090](54260,900,0)Stop (55160,480,0)and (55640,1710,0)stare';
    const qrcLine = '[120,960]Clear (120,420)sky(540,540)';
    const qrcXml = '''
<?xml version="1.0" encoding="utf-8"?>
<QrcInfos>
<Lyric_1 LyricType="1" LyricContent="[ti:Sample]
$qrcLine
"/>
</QrcInfos>
''';

    test('isMatch distinguishes YRC from QRC and LRC', () {
      expect(YrcParser().canParse(yrcLine), isTrue);
      expect(YrcParser().canParse(qrcLine), isFalse);
      expect(YrcParser().canParse('[00:54.260]Stop and stare'), isFalse);
      expect(QrcParser().canParse(yrcLine), isFalse);
      expect(QrcParser().canParse(qrcLine), isTrue);
    });

    test('parseRaw extracts syllable times and keeps spaces', () {
      final model = YrcParser().parse(yrcLine);
      expect(model.lines, hasLength(1));
      final line = model.lines.single;
      expect(line.start.inMilliseconds, 54260);
      expect(line.end!.inMilliseconds, 57350);
      expect(line.text, 'Stop and stare');
      expect(line.words, hasLength(3));
      expect(line.words![0].text, 'Stop ');
      expect(line.words![0].start.inMilliseconds, 54260);
      expect(line.words![0].end!.inMilliseconds, 55160);
      expect(line.words![1].text, 'and ');
      expect(line.words![1].start.inMilliseconds, 55160);
      expect(line.words![1].end!.inMilliseconds, 55640);
      expect(line.words![2].text, 'stare');
      expect(line.words![2].start.inMilliseconds, 55640);
      expect(line.words![2].end!.inMilliseconds, 57350);
    });

    test('literal parentheses stay in YRC words around an invalid time', () {
      const source = '[1000,500]男：(1000,250,0)A (echo) B '
          '(9007199254740,1,0)skip(1250,250,0)(C)';
      final line = LyricDocument.parse(source).lines.single;
      expect(line.text, 'A (echo) B (C)');
      expect(line.words!.map((word) => word.text), ['A (echo) B ', '(C)']);
      expect(
          line.words!.map((word) => word.start.inMilliseconds), [1000, 1250]);
      expect(line.words!.last.end!.inMilliseconds, 1500);
    });

    test('parseRaw joins Netease JSON credit header', () {
      const lyric =
          '{"t":0,"c":[{"tx":"作词: "},{"tx":"Brent Kutzle"}]}\n$yrcLine';
      final model = YrcParser().parse(lyric);
      expect(model.lines, hasLength(2));
      expect(model.lines[0].start.inMilliseconds, 0);
      expect(model.lines[0].text, '作词: Brent Kutzle');
      expect(model.lines[0].words, isNull);
      expect(model.lines[1].text, 'Stop and stare');
    });

    test('parseRaw matches LRC translation by line start', () {
      const translation = '[00:54.260]停下注视';
      final model = YrcParser().parse(
        yrcLine,
        translationLyric: translation,
      );
      expect(model.lines.single.translation, '停下注视');
    });

    test('LyricParser.autoDetect auto-selects YrcParser', () {
      const lyric =
          '{"t":0,"c":[{"tx":"作词: "},{"tx":"Brent Kutzle"}]}\n$yrcLine';
      final model = LyricParser.autoDetect(lyric);
      expect(model.lines, hasLength(2));
      expect(model.lines[1].words, hasLength(3));
    });

    test('LyricParser.autoDetect still handles QRC XML', () {
      final model = LyricParser.autoDetect(qrcXml);
      expect(model.title, 'Sample');
      expect(model.lines.single.text, 'Clear sky');
      expect(model.lines.single.words, hasLength(2));
    });
  });
}
