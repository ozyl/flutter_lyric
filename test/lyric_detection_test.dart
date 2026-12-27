import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('withTtml reuses detection and translation for all nine defaults', () {
    const samples = {
      'LRC': '[00:01]AB',
      'Enhanced LRC': '[00:01]<00:01>A<00:01.5>B<00:02>',
      'ESLRC': '[00:01]A[00:01.5]B[00:02]',
      'SPL': '[0:1]A<0:1.5>B[0:2]\nEmbedded',
      'QRC': '[1000,1000]A(1000,500)B(1500,500)',
      'YRC': '[1000,1000](1000,500,0)A(1500,500,0)B',
      'KRC': '[1000,1000]<0,500,0>A<500,500,0>B',
      'LYS': '[2]A(1000,500)B(1500,500)',
      'LYL': '[type:LyricifyLines]\n[1000,2000]AB',
    };
    final all = LyricParser.withTtml();
    for (final sample in samples.entries) {
      final format = sample.key;
      expect(all.canParse(sample.value), isTrue, reason: format);
      for (final parser in <LyricParser?>[null, all]) {
        final line = LyricDocument.parse(
          sample.value,
          parser: parser,
          translation: '[00:01]External',
        ).lines.single;
        expect(line.text, 'AB', reason: format);
        expect(line.start.inMilliseconds, 1000, reason: format);
        expect(line.translation, 'External', reason: format);
        if (format != 'LRC') {
          expect(line.end!.inMilliseconds, 2000, reason: format);
        }
        if (format != 'LRC' && format != 'LYL') {
          expect(line.words!.last.start.inMilliseconds, 1500, reason: format);
        }
      }
    }
  });

  test('section labels preserve literal XML comment markers in plain lyrics',
      () {
    const text = 'A<!--B </note>-->C';
    const prefix = '<!--\n[1000,500](1000,500,0)Decoy\n-->\n';
    for (final parser in <LyricParser?>[null, LyricParser.withTtml()]) {
      for (final preamble in ['', prefix]) {
        final lrc = LyricDocument.parse('$preamble<Intro>\n[00:01]$text',
            parser: parser);
        expect(lrc.lines.single.text, text);
      }
    }
    for (final parser in <LyricParser?>[
      null,
      LyricParser.withTtml(),
      QrcParser(),
    ]) {
      final qrc = LyricDocument.parse('<Intro>\n[1000,500]$text(1000,500)',
          parser: parser);
      expect(qrc.lines.single.words!.single.text, text);
    }
  });

  test('markers in QRC XML comments cannot select a different parser', () {
    final all = LyricParser.withTtml();
    for (final marker in [
      '[0,100]<0,100,0>Old',
      '[2]Old(0,100)',
      '[0,100](0,100,0)Old',
      '[00:00]Old',
      '[type:LyricifyLines]\n[0,100]Old',
    ]) {
      final disabled = '\uFEFF<QrcInfos><!--\n$marker\n-->';
      final empty = '$disabled</QrcInfos>';
      final source = '$disabled<Lyric_1 LyricContent=""/>'
          '<Lyric_2 LyricContent="[1000,500]Main(1000,500)"/></QrcInfos>';
      expect(all.canParse(empty), isFalse, reason: marker);
      for (final parser in <LyricParser?>[null, all]) {
        expect(LyricDocument.parse(empty, parser: parser).lines, isEmpty);
        final line = LyricDocument.parse(source, parser: parser).lines.single;
        expect(line.text, 'Main', reason: marker);
        expect(line.start.inMilliseconds, 1000);
      }
    }
  });

  test('QRC XML selects a timed track before inspecting other formats', () {
    final all = LyricParser.withTtml();
    for (final marker in [
      '[2]Other(1000,500)',
      '[1000,500](1000,500,0)Other',
      '[type:LyricifyLines]\n[1000,1500]Other',
      '[00:01]Other',
    ]) {
      final other = '<Lyric_2 LyricContent="[ti:Alternate]\n$marker\n"/>';
      final source = '\uFEFF<QrcInfos>'
          '<Lyric_1 LyricContent="[1000,500]Main(1000,500)"/>'
          '$other</QrcInfos>';
      final untimed = '<QrcInfos>$other</QrcInfos>';
      expect(all.canParse(source), isTrue, reason: marker);
      expect(all.canParse(untimed), isFalse, reason: marker);
      for (final parser in <LyricParser?>[null, all]) {
        expect(LyricDocument.parse(untimed, parser: parser).lines, isEmpty);
        final line = LyricDocument.parse(source,
                parser: parser, translation: '[00:01]External')
            .lines
            .single;
        expect(line.text, 'Main', reason: marker);
        expect(line.translation, 'External');
      }
    }
  });

  test('QRC XML skips adjacent tracks with overflowing lines or words', () {
    const huge = '99999999999999999999999999';
    const limit = 9007199254740;
    const source = '\uFEFF<QrcInfos>'
        '<Lyric_1 LyricContent="[$huge,1]Bad(0,1)"/>'
        '<Lyric_2 LyricContent="[$limit,1]Bad(0,1)"/>'
        '<Lyric_3 LyricContent="[0,1]Bad($huge,1)"/>'
        '<Lyric_4 LyricContent="[0,1]Bad($limit,1)"/>'
        '<Lyric_5 LyricContent="&#xFEFF;[ti:Main]&#13;&#10;'
        '[1000,500]A&amp;B(1000,500)"/>'
        '<Lyric_6 LyricContent="[1000,500]Other(1000,500)"/></QrcInfos>';
    expect(QrcParser().canParse(source), isTrue);
    for (final parser in <LyricParser?>[
      null,
      LyricParser.withTtml(),
      QrcParser(),
    ]) {
      final doc = LyricDocument.parse(source, parser: parser);
      expect(doc.title, 'Main');
      expect(doc.lines.single.text, 'A&B');
      expect(doc.lines.single.start.inMilliseconds, 1000);
    }
  });

  test('QRC XML keeps the first valid timing even with empty word text', () {
    const source = '<QrcInfos><Lyric_1 LyricContent="&#xFEFF;'
        '[9007199254740,1]Bad(0,1)&#10;'
        '[0,100]Bad(9007199254740,1)(0,100)"/>'
        '<Lyric_2 LyricContent="[0,100]Other(0,100)"/></QrcInfos>';
    final line = LyricDocument.parse(source).lines.single;
    expect(line.text, isEmpty);
    expect(line.words!.single.end!.inMilliseconds, 100);
  });

  test('QRC XML with no valid timing retains only explicit metadata', () {
    const source = '<QrcInfos><Lyric_1 LyricContent="[ti:Title]&#10;'
        '[0,100]Bad(9007199254740,1)"/>'
        '<Lyric_2 LyricContent="[9007199254740,1]Bad(0,1)"/></QrcInfos>';
    final qrc = QrcParser();
    expect(qrc.canParse(source), isFalse);
    expect(LyricParser.withTtml().canParse(source), isFalse);
    expect(LyricDocument.parse(source).tags, isEmpty);
    expect(qrc.parse(source).title, 'Title');
    expect(qrc.parse(source).lines, isEmpty);
  });

  test('controller opts in per load without changing subsequent loads', () {
    const source = '<tt><body><p begin="1s" end="2s">A</p></body></tt>';
    final controller = LyricController();
    addTearDown(controller.dispose);
    controller.load(source, parser: LyricParser.withTtml());
    expect(controller.document!.lines.single.text, 'A');
    controller.load(source);
    expect(controller.document!.lines, isEmpty);
    controller.load(source, parser: TtmlParser());
    expect(controller.document!.lines.single.text, 'A');
  });

  test('millisecond formats identify the word syntax on the same line', () {
    final samples = <LyricParser, String>{
      QrcParser(): '[1000,500]A (1,2,3)(1000,500)',
      YrcParser(): '[1000,500](1000,500,0)A',
      KrcParser(): '[1000,500]<0,500,0>A (1,2)',
      LysParser(): '[2]A(1000,500)',
      LylParser(): '[type:LyricifyLines]\n[1000,1500]A',
    };
    for (final sample in samples.entries) {
      final input = '\uFEFF[ti:Test]\r' + sample.value;
      expect(samples.keys.where((p) => p.canParse(input)), [sample.key]);
      final line = LyricDocument.parse(input).lines.single;
      expect(line.start.inMilliseconds, 1000);
      expect(line.end!.inMilliseconds, 1500);
      expect(line.text, startsWith('A'));
    }
  });

  test('YRC detects rows with prefixes and omits them from parsed text', () {
    for (final prefix in ['\u3000', '男：', 'Singer: \t', '【男】', '(合)', '<男>']) {
      final source = '[1000,800]$prefix(1000,800,0)A';
      expect(YrcParser().canParse(source), isTrue, reason: prefix);
      for (final document in [
        LyricDocument.parse(source),
        LyricDocument.parse(source, parser: LyricParser.withTtml()),
        LyricParser.autoDetect(source, parsers: [YrcParser()]),
        YrcParser().parse(source),
      ]) {
        final line = document.lines.single;
        expect(line.text, 'A', reason: prefix);
        expect(line.words!.single.text, 'A', reason: prefix);
        expect(line.words!.single.start.inMilliseconds, 1000);
        expect(line.words!.single.end!.inMilliseconds, 1800);
      }
    }
  });

  test('YRC singer labels allow literal number pairs between syllables', () {
    for (final prefix in ['男：', 'Singer: \t', '【男】', '(合)', '<男>', '\u3000']) {
      final source = '[1000,800]$prefix(1000,400,0)A (1,2) (1400,400,0)B';
      expect(YrcParser().canParse(source), isTrue, reason: prefix);
      for (final parser in <LyricParser?>[
        null,
        LyricParser.withTtml(),
        YrcParser()
      ]) {
        final line = LyricDocument.parse(source, parser: parser).lines.single;
        expect(line.text, 'A (1,2) B');
        expect(
            line.words!.map((word) => word.start.inMilliseconds), [1000, 1400]);
      }
    }
  });

  test('free-form YRC prefixes do not turn numeric asides into QRC', () {
    const source = '[1000,1000]Voice A (1000,1000,0)Alpha (1,2) beta';
    expect(QrcParser().canParse(source), isFalse);
    for (final parser in <LyricParser?>[
      null,
      LyricParser.withTtml(),
      YrcParser()
    ]) {
      final line = LyricDocument.parse(source, parser: parser).lines.single;
      expect(line.text, 'Alpha (1,2) beta');
      expect(line.words!.single.start.inMilliseconds, 1000);
      expect(line.words!.single.end!.inMilliseconds, 2000);
    }
    const xml = '<QrcInfos><Lyric_1 LyricContent="$source"/>'
        '<Lyric_2 LyricContent="[2000,500]Main(2000,500)"/></QrcInfos>';
    expect(LyricDocument.parse(xml).lines.single.text, 'Main');

    const trailing = '[1000,800]Text (1000,400,0)A(1,2)';
    expect(YrcParser().canParse(trailing), isTrue);
    expect(LyricDocument.parse(trailing).lines.single.text, 'A(1,2)');
  });

  test('ambiguous singer labels keep usable QRC times and skip invalid YRC',
      () {
    const limit = 9007199254740;
    for (final source in [
      '[1000,800]男：(1000,400,0)A(1000,800)',
      '[1000,800]男：($limit,1,0)A(1,2)',
      '[1000,800]Text (1000,400,0)A(1100,200)',
    ]) {
      expect(YrcParser().canParse(source), isFalse, reason: source);
      expect(LyricDocument.parse(source).lines.single.text,
          QrcParser().parse(source).lines.single.text);
    }
    expect(YrcParser().canParse('[$limit,1]男：(0,1,0)A(1,2)'), isFalse);
    const recovered = '[1000,800]男：($limit,1,0)X(1400,400,0)B (1,2)';
    expect(LyricDocument.parse(recovered).lines.single.text, 'B (1,2)');
  });

  test('YRC prefixes stay on one line and cannot consume other formats', () {
    for (final source in [
      '[1000,800]\n(1000,800,0)A',
      '[1000,800]男：\r(1000,800,0)A',
      '[1000,800]男：(1,2,3)A(1000,800)',
      '[1000,800]【男】(1,2,3)A(1000,800)',
      '[1000,800]<0,800,0>男：(1,2,3)A',
      '[1000,800] \t<0,800,0>男：(1,2,3)A',
      '[00:01]男：(1,2,3)A',
    ]) {
      expect(YrcParser().canParse(source), isFalse, reason: source);
    }
  });

  test('numbers inside LRC lyrics and tags do not trigger platform parsers',
      () {
    const text = 'A (1000,500,0) <0,500,0> (1000,500) <03> [Chorus]';
    final doc = LyricDocument.parse('[ti:(1,2,3)]\n[00:01]$text');
    expect(doc.lines.single.text, text);
    expect(doc.lines.single.words, isNull);
    expect(doc.title, '(1,2,3)');
    for (final source in ['', 'text', '(1000,500,0)A', '[0,10]\nA(0,10)']) {
      expect(LyricDocument.parse(source).lines, isEmpty, reason: source);
    }
  });

  test('explicit and custom parsers retain first-match precedence', () {
    const xml = '<QrcInfos><Lyric_1 LyricContent="[1000,500]Main(1000,500)"/>'
        '<Lyric_2 LyricContent="\n[2]Other(1000,500)\n"/></QrcInfos>';
    final alternate =
        LyricParser.autoDetect(xml, parsers: [LysParser(), QrcParser()]);
    expect(alternate.lines.single.text, 'Other');

    const source = '[00:01]A<00:01.50>B<00:02>';
    final custom = LyricParser.autoDetect(source,
        parsers: [LrcParser(), EnhancedLrcParser()]);
    expect(custom.lines.single.text, 'A<00:01.50>B<00:02>');
    final controller = LyricController();
    addTearDown(controller.dispose);
    controller.load(source, vocalStart: const Duration(seconds: 1));
    controller.setPosition(const Duration(milliseconds: 1200));
    expect(controller.activeLine!.words, hasLength(2));
    expect(controller.document!.vocalStart!.inSeconds, 1);
    controller.load(source, parser: LrcParser());
    expect(controller.activeLine!.text, custom.lines.single.text);
  });
}
