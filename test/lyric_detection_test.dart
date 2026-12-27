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

  test('YRC accepts Unicode spacing and singer labels before the first word',
      () {
    for (final prefix in ['\u3000', '男：', 'Singer: \t', '【男】', '(合)', '<男>']) {
      final source = '[1000,800]$prefix(1000,800,0)A';
      expect(YrcParser().canParse(source), isTrue, reason: prefix);
      for (final document in [
        LyricDocument.parse(source),
        LyricParser.autoDetect(source, parsers: [YrcParser()]),
      ]) {
        final line = document.lines.single;
        expect(line.text, 'A');
        expect(line.words!.single.start.inMilliseconds, 1000);
        expect(line.words!.single.end!.inMilliseconds, 1800);
      }
    }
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
