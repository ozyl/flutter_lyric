import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const alt = '[1000,500]Alt(1000,500)';
  const main = '[2000,500]Main(2000,500)';
  const decoys = [
    'data-LyricContent="$alt"',
    'other:LyricContent="$alt"',
    'note=\'prefix > LyricContent="$alt"\'',
    'note="prefix > LyricContent = \'$alt\'"',
  ];

  for (final text in ['(1,2,3)Ready', '(1000,800,0)Go', '<0,800,0>Start']) {
    test('LRC to QRC keeps leading marker-like text: $text', () {
      const duration = Duration(milliseconds: 800);
      final qrc = LrcToQrcUtil.convert('[00:01]$text', lastDuration: duration);
      expect(qrc, '[1000,800]$text(1000,800)');
      for (final parser in <LyricParser?>[
        QrcParser(),
        null,
        LyricParser.withTtml(),
      ]) {
        final line = LyricDocument.parse(qrc, parser: parser).lines.single;
        expect(line.text, text);
        expect(line.words!.single.start.inMilliseconds, 1000);
        expect(line.words!.single.end!.inMilliseconds, 1800);
      }
      expect(QrcParser().canParse(qrc), isTrue);
      expect(KrcParser().canParse(qrc), isFalse);
      expect(YrcParser().canParse(qrc), isFalse);
    });
  }

  test('QRC preserves a leading angle marker before a delayed word', () {
    const text = '<1,2,3>Ready';
    const raw = '[1000,1000]$text(1200,300)';
    const xml = '<QrcInfos><Lyric_1 LyricContent="'
        '[1000,1000]&lt;1,2,3&gt;Ready(1200,300)"/>'
        '<Lyric_2 LyricContent="$main"/></QrcInfos>';
    for (final source in [raw, xml]) {
      expect(QrcParser().canParse(source), isTrue);
      for (final parser in <LyricParser?>[
        null,
        QrcParser(),
        LyricParser.withTtml(),
      ]) {
        final line = LyricDocument.parse(source, parser: parser).lines.single;
        expect(line.text, text);
        expect(line.words!.single.start.inMilliseconds, 1200);
        expect(line.words!.single.end!.inMilliseconds, 1500);
      }
    }
    expect(KrcParser().parse(raw).lines.single.text, 'Ready(1200,300)');
  });

  for (final prefix in ['(1,2,3)', '(1000,400,0)', '<0,400,0>']) {
    test('QRC keeps leading $prefix before multiple timed words', () {
      final raw = '[1000,800]${prefix}A(1000,400)B(1400,400)';
      final track = '<Lyric_1 LyricContent="$raw"/>';
      final xml = '<QrcInfos>$track<Lyric_2 LyricContent="$main"/></QrcInfos>';
      for (final source in [track, xml, raw]) {
        expect(QrcParser().canParse(source), isTrue);
        for (final parser in <LyricParser?>[
          QrcParser(),
          null,
          LyricParser.withTtml()
        ]) {
          final line = LyricDocument.parse(source, parser: parser).lines.single;
          expect(line.words!.map((word) => word.text), ['${prefix}A', 'B']);
          expect(line.words!.last.end!.inMilliseconds, 1800);
        }
      }
    });
  }

  test('out-of-range pairs cannot turn a triple into a QRC word', () {
    for (final prefix in ['(1000,800,0)', '<0,800,0>']) {
      final other = '[1000,800]${prefix}Text (1000,9007199254740)';
      final xml = '<QrcInfos><Lyric_1 LyricContent="$other"/>'
          '<Lyric_2 LyricContent="$main"/></QrcInfos>';
      expect(LyricDocument.parse(xml).lines.single.text, 'Main');
    }
  });

  test('an unrelated trailing number pair stays literal in YRC and KRC', () {
    for (final prefix in ['(1000,800,0)', '<0,800,0>']) {
      final raw = '[1000,800]${prefix}Ready (1,2)';
      expect(QrcParser().canParse(raw), isFalse);
      expect(LyricDocument.parse(raw).lines.single.text, 'Ready (1,2)');
    }
  });

  test('a numeric aside inside the first syllable is not a QRC track', () {
    for (final prefix in ['(0,800,0)', '<0,800,0>']) {
      final raw = '[0,800]${prefix}Ready (1,2)';
      expect(QrcParser().canParse(raw), isFalse);
      expect(LyricDocument.parse(raw).lines.single.text, 'Ready (1,2)');
      final xml = '<QrcInfos><Lyric_1 LyricContent="$raw"/>'
          '<Lyric_2 LyricContent="$main"/></QrcInfos>';
      expect(LyricDocument.parse(xml).lines.single.text, 'Main');
    }
  });

  test('KRC keeps a trailing pair whose time overlaps a syllable', () {
    const raw = '[1000,1000]<100,400,0>Ready (1200,300)';
    expect(QrcParser().canParse(raw), isFalse);
    final line = LyricDocument.parse(raw).lines.single;
    expect(line.text, 'Ready (1200,300)');
    expect(line.words!.single.start.inMilliseconds, 1100);
  });

  for (final label in ['', '<Intro>']) {
    test('plain QRC ignores unrelated numeric pairs with label "$label"', () {
      final prefix = label.isEmpty ? '' : '$label\n';
      final input = '$prefix[ti:Title]\r\n[00:12]Next (1,2)\r\n$main\r'
          'Note (3,4)\n[3000,]Bad(3,4)\n$alt';
      for (final parser in <LyricParser?>[
        null,
        QrcParser(),
        LyricParser.withTtml()
      ]) {
        final doc = LyricDocument.parse(input,
            parser: parser, translation: '[00:02]Translation');
        expect(doc.title, 'Title');
        expect(doc.lines.map((line) => line.text), ['Alt', 'Main']);
        expect(
            doc.lines.map((line) => line.start.inMilliseconds), [1000, 2000]);
        expect(doc.lines.last.translation, 'Translation');
      }
    });
  }

  test('section labels preserve closing markup within plain QRC rows', () {
    for (final text in ['<b>A</b>', '<Intro>A</Intro>']) {
      final source = '<Intro>\r\n[1000,500]$text(1000,500)\r\n$main';
      expect(QrcParser().canParse(source), isTrue);
      for (final parser in <LyricParser?>[
        null,
        QrcParser(),
        LyricParser.withTtml(),
      ]) {
        final doc = LyricDocument.parse(source, parser: parser);
        expect(doc.lines.map((line) => line.text), [text, 'Main']);
        expect(doc.lines.first.words!.single.text, text);
      }
    }
  });

  test('plain QRC parses timed rows after a formatted heading', () {
    for (final heading in [
      '<b>Intro</b>',
      '<b title="Intro > verse"><b>Intro</b></b>',
    ]) {
      final source = '$heading\r\n[ti:Title]\r\n$main';
      final qrc = QrcParser();
      expect(qrc.canParse(source), isTrue, reason: heading);
      for (final parser in <LyricParser?>[null, qrc, LyricParser.withTtml()]) {
        final doc = LyricDocument.parse(source, parser: parser);
        expect(doc.title, 'Title');
        final line = doc.lines.single;
        expect(line.text, 'Main');
        expect(line.start.inMilliseconds, 2000);
        expect(line.words!.single.end!.inMilliseconds, 2500);
      }
    }
  });

  test('explicit QRC handles ambiguous rows after a section label', () {
    const text = 'Voice (1000,500,0)A';
    const source = '<Intro>\n[1000,500]${text}(1,2)';
    expect(YrcParser().canParse(source), isTrue);
    expect(QrcParser().parse(source).lines.single.text, text);
  });

  test('bare XML roots do not expose raw QRC rows', () {
    for (final tag in ['QrcInfos', 'Lyric_1', 'tt', 'Other']) {
      for (final separator in ['\n', '']) {
        final xml = '<$tag>\n$main$separator</$tag>';
        expect(QrcParser().canParse(xml), isFalse);
        expect(QrcParser().parse(xml).lines, isEmpty);
        expect(LyricDocument.parse(xml).lines, isEmpty);
      }
    }
    for (final xml in [
      '<Other><Other>Intro</Other>\n$main\n</Other>',
      '<Other><![CDATA[</Other>\n$main\n]]></Other>',
    ]) {
      expect(QrcParser().canParse(xml), isFalse);
      expect(QrcParser().parse(xml).lines, isEmpty);
      expect(LyricDocument.parse(xml).lines, isEmpty);
    }
  });

  test('QRC skips singer-labelled YRC rows with literal numeric pairs', () {
    const yrc = '[1000,800]男：(1000,400,0)A (1,2) (1400,400,0)B';
    const lateYrc = '[1000,800]男：(9007199254740,1,0)X (1,2) (1400,400,0)B';
    const other = '<Lyric_1 LyricContent="[ti:Alt]\n$yrc\n$lateYrc"/>';
    const xml = '<QrcInfos>$other<Lyric_2 LyricContent="$main"/></QrcInfos>';
    const mixed = '<Lyric_1 LyricContent="$yrc\n[00:01]Text (1,2)\n$main"/>';
    expect(YrcParser().canParse(yrc), isTrue);
    expect(QrcParser().canParse(yrc), isFalse);
    expect(QrcParser().canParse(other), isFalse);
    expect(QrcParser().parse(other).title, 'Alt');
    for (final parser in <LyricParser?>[
      null,
      QrcParser(),
      LyricParser.withTtml()
    ]) {
      expect(LyricDocument.parse(other, parser: parser).lines, isEmpty);
      for (final input in [xml, mixed]) {
        final line = LyricDocument.parse(input, parser: parser).lines.single;
        expect(line.text, 'Main');
        expect(line.start.inMilliseconds, 2000);
      }
    }
  });

  test('QRC containers without content cannot expose multiline attributes', () {
    for (final marker in [
      '[00:01]Other',
      '[1000,500](1000,500,0)Other',
      '[1000,500]<0,500,0>Other',
      '[2]Other(1000,500)',
      '[type:LyricifyLines]\n[1000,1500]Other',
    ]) {
      final decoy = 'data-LyricContent="[ti:disabled]\n$marker\n"';
      for (final xml in [
        '<QrcInfos><Lyric $decoy/></QrcInfos>',
        '\uFEFF<?xml version="1.0"?>\n<Lyric_1 $decoy/>',
        '<Lyric_1 $decoy',
      ]) {
        expect(LyricParser.withTtml().canParse(xml), isFalse, reason: marker);
        expect(LyricDocument.parse(xml).lines, isEmpty, reason: marker);
      }
    }
    for (final label in ['Intro', 'Lyric-Note', 'QrcInfosExtra']) {
      expect(LyricDocument.parse('<$label>\n[00:01]A').lines.single.text, 'A');
    }
  });

  test('QRC selects an exact LyricContent attribute outside quoted values', () {
    for (final decoy in decoys) {
      final xml = '\uFEFF<QrcInfos><Lyric_1 $decoy LyricContent="[ti:Title]"/>'
          '<Lyric_2 $decoy\nLyricContent = \'$main\'/>'
          '<Lyric_3 LyricContent="$alt"/></QrcInfos>';
      for (final parser in <LyricParser?>[
        null,
        QrcParser(),
        LyricParser.withTtml(),
      ]) {
        final line = LyricDocument.parse(xml, parser: parser).lines.single;
        expect(line.text, 'Main', reason: decoy);
        expect(line.start.inMilliseconds, 2000);
      }
    }
  });

  test('LyricContent on metadata cannot supply a QRC track', () {
    final qrc = QrcParser();
    final withTtml = LyricParser.withTtml();
    for (final tag in ['QrcHeadInfo', 'LyricInfo', 'Lyric_1Extra']) {
      const other = '[00:01]Other';
      final metadata = '<$tag LyricContent="[ti:Metadata]\n$alt\n$other\n"/>';
      final empty = '<QrcInfos>$metadata</QrcInfos>';
      final input =
          '<QrcInfos>$metadata<Lyric_1 LyricContent="$main"/></QrcInfos>';
      expect(qrc.canParse(empty), isFalse, reason: tag);
      expect(withTtml.canParse(empty), isFalse, reason: tag);
      for (final parser in <LyricParser?>[null, qrc, withTtml]) {
        final doc = LyricDocument.parse(empty, parser: parser);
        expect(doc.lines, isEmpty, reason: tag);
        expect(doc.tags, isEmpty, reason: tag);
        final line = LyricDocument.parse(input, parser: parser).lines.single;
        expect(line.text, 'Main', reason: tag);
        expect(line.start.inMilliseconds, 2000);
      }
    }
  });

  test('unrelated XML attributes do not supply QRC lyrics', () {
    for (final decoy in decoys) {
      final xml = '<QrcInfos><Lyric $decoy/></QrcInfos>';
      expect(QrcParser().canParse(xml), isFalse, reason: decoy);
      expect(QrcParser().parse(xml).lines, isEmpty, reason: decoy);
      expect(LyricDocument.parse(xml).lines, isEmpty, reason: decoy);
    }
  });

  test('QRC ignores unused markup and lyric rows in a document type', () {
    const prolog = '\uFEFF<?xml version="1.0"?>\n<!-- note -->'
        '<!DOCTYPE QrcInfos [\n'
        '<!-- This ]> is inside a DTD comment. -->\n'
        '<!ENTITY punctuation "quotes > ]>">\n'
        '<!ENTITY unused \'<Lyric LyricContent="$alt"/>\'>\n'
        '<!ENTITY note "first\n[00:01]Decoy\nlast">\n]>';
    const empty = '$prolog<QrcInfos/>';
    const input = '$prolog<QrcInfos><Lyric LyricContent="$main"/></QrcInfos>';
    expect(QrcParser().canParse(empty), isFalse);
    expect(LyricParser.withTtml().canParse(empty), isFalse);
    for (final parser in <LyricParser?>[
      null,
      QrcParser(),
      LyricParser.withTtml()
    ]) {
      expect(LyricDocument.parse(empty, parser: parser).lines, isEmpty);
      final doc = LyricDocument.parse(input, parser: parser);
      expect(doc.lines.single.text, 'Main');
    }
    const raw = '[1000,500]<!DOCTYPE Title>(1000,500)';
    expect(LyricDocument.parse(raw).lines.single.text, '<!DOCTYPE Title>');
  });

  test('QRC skips markup embedded in metadata and preserves plain text', () {
    const fake = '<Lyric LyricContent="$alt"/>';
    for (final metadata in [
      '<![CDATA[$fake]]>',
      '<?note $fake?>',
      "<Meta text='$fake'/>",
    ]) {
      final xml = '<QrcInfos>$metadata<Lyric LyricContent="$main"/></QrcInfos>';
      expect(LyricDocument.parse(xml).lines.single.text, 'Main');
    }
    const raw = '\uFEFF[1000,500]LyricContent="A"(1000,500)';
    expect(LyricDocument.parse(raw).lines.single.text, 'LyricContent="A"');
  });
}
