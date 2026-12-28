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

  group('conflicting format markers', () {
    test('a late LYL declaration overrides coverage only with a range', () {
      const type = '[TYPE: Lyricify Lines]';
      final lrc = List.generate(128, (i) => '[$i:01]A').join('\n');
      expect(LyricDocument.parse('$lrc\n$type').lines, hasLength(128));
      final source = '$lrc\n[1000,1500]B(1000,500)\n$type';
      final line = LyricDocument.parse(source).lines.single;
      expect(line.text, 'B(1000,500)');
      expect(line.end!.inMilliseconds, 1500);
      expect(line.words, isNull);
    });

    test('aligned QRC words take precedence over literal leading triples', () {
      const ambiguous = '[1000,500]<1,2,3>A(1000,500)\n'
          '[2000,500](1,2,3)B(2000,500)';
      final auto = LyricDocument.parse(ambiguous);
      expect(auto.lines.map((l) => l.text), ['<1,2,3>A', '(1,2,3)B']);
      final explicit = LyricDocument.parse(ambiguous, parser: QrcParser());
      expect(explicit.lines.map((l) => l.text), ['<1,2,3>A', '(1,2,3)B']);
      final custom = LyricParser.autoDetect(ambiguous,
          parsers: [QrcParser(), FallbackParser()]);
      expect(custom.lines.map((l) => l.text), ['<1,2,3>A', '(1,2,3)B']);

      const source = '$ambiguous\n[3000,500]C(3000,500)';
      final lines = LyricDocument.parse(source).lines;
      expect(lines.map((l) => l.text), ['<1,2,3>A', '(1,2,3)B', 'C']);
    });

    test('ties use format priority even after an SPL chorus repeats', () {
      var source = '[0:1][0:2]LRC';
      const candidates = {
        '[1000,500]QRC(1000,500)': 'QRC',
        '[1000,500](1000,500,0)YRC': 'YRC',
        '[1000,500]<0,500,0>KRC': 'KRC',
        '[4]LYS(1000,500)': 'LYS',
      };
      for (final entry in candidates.entries) {
        source = '$source\n${entry.key}';
        expect(LyricDocument.parse(source).lines.single.text, entry.value,
            reason: source);
      }
    });

    test('QRC XML takes precedence even with only YRC-like text', () {
      const source = '\uFEFF<?xml version="1.0"?>\n'
          '<Lyric_1 LyricContent="[ti:Test]\r\n'
          '[1000,500](1,2,3)A(1000,500)"/>';
      expect(QrcParser().canParse(source), isTrue);
      for (final parser in <LyricParser?>[null, LyricParser.withTtml()]) {
        final doc = LyricDocument.parse(source, parser: parser);
        expect(doc.title, 'Test');
        expect(doc.lines.single.text, '(1,2,3)A');
        expect(doc.lines.single.words!.single.start.inMilliseconds, 1000);
      }
      expect(QrcParser().canParse('<x LyricContent="[1000,500]A"/>'), isFalse);
    });

    test('QRC uses the matching quote and skips incomplete attributes', () {
      const source = '''<Lyric_1 LyricContent='[100,300]A"B(100,300)'
          extra="[400,300]ignored(400,300)"/>''';
      expect(LyricDocument.parse(source).lines.single.text, 'A"B');
      expect(QrcParser().canParse('<x LyricContent="[100,300]A(100,300)'),
          isFalse);
    });

    test('Unicode separators preserve multiline markers and source line counts',
        () {
      for (final separator in ['\u2028', '\u2029']) {
        final source = '[1000,500](1000,500,0)A$separator[2]B(1500,500)\n'
            '[2]C(2000,500)';
        expect(LyricDocument.parse(source).lines.single.text, 'C');
        final lyl = '[1000,2000]A(1000,500)$separator[type:LyricifyLines]';
        expect(LyricDocument.parse(lyl).lines.single.words, isNull);
      }
    });

    test('converted QRC keeps literal leading triples and all word times', () {
      for (final prefix in ['(1,2,3)', '<1,2,3>']) {
        final source = LrcToQrcUtil.convert(
          '[00:01]A\n[00:02]${prefix}B',
          lastDuration: const Duration(seconds: 1),
        );
        for (final parser in <LyricParser?>[null, LyricParser.withTtml()]) {
          final lines = LyricDocument.parse(
            source,
            parser: parser,
            translation: '[00:02]译文',
          ).lines;
          expect(lines.map((l) => l.text), ['A', '${prefix}B']);
          expect(lines.map((l) => l.words!.single.start.inMilliseconds),
              [1000, 2000]);
          expect(lines.last.translation, '译文');
        }
      }
    });

    test('counts matching source lines independently of order and word count',
        () {
      const stray = '[2]X(1,1)Y(2,1)Z(3,1)';
      const cases = [
        '[1000,500]<0,500,0>A\r[2000,500]<0,500,0>B',
        '[1000,500](1000,500,0)A\r[2000,500](2000,500,0)B',
        '[1000,500]A(1000,500)\r[2000,500]B(2000,500)',
        '[00:01]A\r[00:02]B',
        '[00:01]A<00:01.5>\r[00:02]B',
        '[0:1]A\r[0:2]B',
      ];
      for (final lyrics in cases) {
        for (final source in ['$stray\r$lyrics', '$lyrics\r$stray']) {
          final lines = LyricDocument.parse('\uFEFF$source').lines;
          expect(lines.map((l) => l.text), ['A', 'B'], reason: source);
        }
      }
    });

    test('QRC-like numbers outside a KRC line do not increase QRC coverage',
        () {
      const source = '[1000,500]<0,500,0>A (1,2)\n'
          '[2000,500]<0,500,0>B (1,2)\n'
          '[3000,500]X(3000,500)';
      final lines = LyricDocument.parse(source).lines;
      expect(lines.map((l) => l.text), ['A (1,2)', 'B (1,2)']);
    });

    test('a YRC document skips triples embedded inside another format', () {
      const source = '[1000,500](1000,500,0)A\n'
          '[2000,500] (2000,500,0)B\n'
          '[3000,500]X (1,2,3)(3000,500)';
      expect(LyricDocument.parse(source).lines.map((l) => l.text), ['A', 'B']);
    });

    test('only the default detector resolves competing formats by coverage',
        () {
      const single = '[1000,500]<0,500,0>A';
      const yrc = '[2000,500](2000,500,0)B\n[3000,500](3000,500,0)C';
      const source = '$single\n$yrc';
      expect(LyricDocument.parse(source).lines.map((l) => l.text), ['B', 'C']);
      expect(LyricDocument.parse(source, parser: KrcParser()).lines.single.text,
          'A');
      final custom =
          LyricParser.autoDetect(source, parsers: [KrcParser(), YrcParser()]);
      expect(custom.lines.single.text, 'A');
      const other = '[2000,500](2000,500,0)B';
      for (final tied in ['$other\n$single', '$single\n$other']) {
        expect(LyricDocument.parse(tied).lines.single.text, 'A');
      }
    });
  });

  test('LRC dialects share coverage and combine markers across lines', () {
    const source = '[00:01]A<00:02>\n[2]X(1000,500)\n'
        '[00:01]甲\n[2]Y(2000,500)\n[00:03]B[00:04]';
    final lines = LyricDocument.parse(source).lines;
    expect(lines.map((l) => l.text), ['A', 'B']);
    expect(lines.first.translation, '甲');
    expect(lines.map((l) => l.end!.inSeconds), [2, 4]);
    expect(lines.map((l) => l.words), everyElement(isNull));
  });

  test('a later shared chorus start changes how a lone note is read', () {
    const source = '[00:01] [00:03]A\n[awlrc:lrc:QQ==]\n甲';
    final repeated = LyricDocument.parse('$source\n[00:04]C').lines.take(2);
    expect(repeated.map((l) => l.translation), ['甲', '甲']);
    final shared = LyricDocument.parse('$source\n[00:03.000]B').lines;
    expect(shared.map((l) => l.text), ['A', 'A', 'B']);
    expect(shared.every((l) => l.translation == null), isTrue);
  });

  test('a single untimed note does not collapse same-time LRC lines', () {
    const source = '[00:01]A\n[00:01]B\nEdited by X';
    final lines = LyricDocument.parse(source).lines;
    expect(lines.map((l) => l.text), ['A', 'B']);
    expect(lines.every((l) => l.translation == null), isTrue);
    final explicit = LyricDocument.parse(source, parser: SplParser());
    expect(explicit.lines.single.translation, 'B\nEdited by X');
  });

  test('multiple untimed translations still identify SPL with shared starts',
      () {
    const source = '[00:01]A\n[00:01.00]B\n[00:02]C\n丙\nC2\n[00:03]D\n丁';
    final lines = LyricDocument.parse(source).lines;
    expect(lines.map((l) => l.text), ['A', 'C', 'D']);
    expect(lines.map((l) => l.translation), ['B', '丙\nC2', '丁']);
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
