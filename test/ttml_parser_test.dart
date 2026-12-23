import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LyricParser.withTtml', () {
    test('TTML is opt-in and keeps external translations and vocalStart', () {
      const source = '<tt><body><p begin="10s" end="12s">A'
          '<span role="x-translation">Embedded</span></p></body></tt>';
      const vocalStart = Duration(milliseconds: 9999);
      expect(LyricParser.autoDetect(source).lines, isEmpty);
      expect(LyricDocument.parse(source).lines, isEmpty);
      for (final parser in [LyricParser.withTtml(), TtmlParser()]) {
        expect(parser.canParse(source), isTrue);
        final doc = LyricDocument.parse(
          source,
          parser: parser,
          translation: '[00:10]External',
          vocalStart: vocalStart,
        );
        expect(doc.vocalStart, vocalStart);
        expect(doc.lines.single.start.inSeconds, 10);
        expect(doc.lines.single.text, 'A');
        expect(doc.lines.single.translation, 'External');
      }
      // Opting in must not change later default parsing in this process.
      expect(LyricDocument.parse(source).lines, isEmpty);
    });

    test('recognizes other formats and keeps QRC XML out of the TTML parser',
        () {
      final parser = LyricParser.withTtml();
      const qrc = '<?xml version="1.0"?><!-- <tt> -->'
          '<Lyric_1 LyricContent="[100,200]A(100,200)"/>';
      expect(TtmlParser().canParse(qrc), isFalse);
      expect(parser.canParse(qrc), isTrue);
      final qrcLine = parser.parse(qrc).lines.single;
      expect(qrcLine.words!.single.text, 'A');
      expect(qrcLine.end!.inMilliseconds, 300);
      const lrc = '[00:01]B';
      expect(parser.canParse(lrc), isTrue);
      final line = parser.parse(lrc, translationLyric: '[00:01]乙').lines.single;
      expect(line.text, 'B');
      expect(line.translation, '乙');
      const html = '<html><p begin="1s">A</p></html>';
      expect(parser.canParse(html), isFalse);
      expect(parser.parse(html).lines, isEmpty);
    });
  });

  group('TtmlParser', () {
    test('recognizes a standalone timed paragraph', () {
      final parser = TtmlParser();
      expect(parser.canParse('<html><p begin="1s">A</p></html>'), isFalse);
      expect(parser.canParse('<p>text</p>'), isFalse);
      const source = '<p begin="10s" end="12s">'
          '<span begin="10s" dur=".5s">你</span>'
          '<span begin="10.5s" end="12s">好</span></p>';
      expect(parser.canParse(source), isTrue);
      expect(LyricDocument.parse(source).lines, isEmpty);
      final line = LyricDocument.parse(source, parser: LyricParser.withTtml())
          .lines
          .single;
      expect(line.text, '你好');
      expect(line.end!.inSeconds, 12);
      expect(line.words!.first.end!.inMilliseconds, 10500);
      expect(line.words!.last.start.inMilliseconds, 10500);
    });

    test(
        'preserves mixed text, spaces and XML entities with namespace prefixes',
        () {
      const source = '''\uFEFF<?xml version="1.0"?>
<!-- timed lyrics -->
<t:tt xmlns:t="http://www.w3.org/ns/ttml">
  <t:body><t:div>
    <t:p begin="01:02:03.45" dur="1250ms">
      <t:span begin="01:02:03.5" end="01:02:04"> A &amp; </t:span> <t:span begin="3724.00" dur=".5s">B</t:span>!
    </t:p>
    <t:p begin="01:03.125" end="1.1m"><![CDATA[<plain>]]><t:br/>line</t:p>
  </t:div></t:body>
</t:tt>''';
      final lines =
          LyricDocument.parse(source, parser: LyricParser.withTtml()).lines;
      expect(lines, hasLength(2));
      expect(lines.first.text, '<plain>\nline');
      expect(lines.first.words, isNull);
      expect(lines.first.start.inMilliseconds, 63125);
      expect(lines.first.end!.inMilliseconds, 66000);
      final line = lines.last;
      expect(line.start.inMilliseconds, 3723450);
      expect(line.end!.inMilliseconds, 3724700);
      expect(line.text, ' A &  B!');
      expect(line.words!.map((w) => w.text), [' A & ', 'B']);
      expect(line.words!.first.start.inMilliseconds, 3723500);
      expect(line.words!.last.end!.inMilliseconds, 3724500);
    });

    test('keeps main vocals separate and resolves translations by priority',
        () {
      const source = '''
<tt xmlns="http://www.w3.org/ns/ttml" xmlns:i="http://itunes.apple.com/lyric-ttml-extensions"
    xmlns:m="http://www.w3.org/ns/ttml#metadata" xmlns:a="http://www.example.com/amll">
  <head><metadata>
    <p begin="0s">Metadata</p>
    <a:meta key="musicName" value="Title"/>
    <a:meta key="artists" value="Artist"/>
    <a:meta key="album" value="Album"/>
    <iTunesMetadata>
      <translations><translation>
        <text for="L1">Head</text>
        <text for="L2">Two<span m:role="x-bg">Other</span></text>
      </translation></translations>
      <transliterations><transliteration><text for="L2">Er</text></transliteration></transliterations>
    </iTunesMetadata>
  </metadata></head>
  <body><div>
    <p i:key="L1" begin="1s" end="2s">
      <span begin="1s" dur="1s">一</span>
      <span m:role="x-roman">Yi</span>
      <span m:role="x-bg"><span begin="1s" end="2s">Echo</span></span>
      <span m:role="x-translation"><span>One</span></span>
    </p>
    <p i:key="L2" begin="2s">二</p>
    <p m:role="x-roman" begin="2s">Er</p>
  </div></body>
</tt>''';
      final doc = LyricDocument.parse(source, parser: LyricParser.withTtml());
      expect([doc.title, doc.artist, doc.album], ['Title', 'Artist', 'Album']);
      expect(doc.lines.first.words!.single.text, '一');
      expect(doc.lines.map((l) => l.text), ['一', '二']);
      expect(doc.lines.map((l) => l.translation), ['One', 'Two']);
      final explicit = TtmlParser()
          .parse(source, translationLyric: '[00:01.005]External\n[00:02]//');
      expect(explicit.lines.map((l) => l.translation), ['External', 'Two']);
    });

    test('infers bounds from inner timed words without duplicating wrappers',
        () {
      const source = '''
<tt xmlns:s="http://www.w3.org/ns/ttml#styling"><body><div>
  <p><span begin="2s" end="5s">
    <span begin="2.1s" end="3.4s"><span s:ruby="base">時</span><span s:ruby="text">とき</span></span>
    <span begin="3.5s" dur="1s">間</span>
  </span></p>
</div></body></tt>''';
      final line = LyricDocument.parse(source, parser: LyricParser.withTtml())
          .lines
          .single;
      expect(line.text, '時間');
      expect(line.start.inMilliseconds, 2100);
      expect(line.end!.inMilliseconds, 4500);
      expect(line.words!.map((w) => w.text), ['時', '間']);
    });

    test('paragraph-relative spans cannot end before the line starts', () {
      const input = '<tt><body><p begin="10s">'
          '<span begin="0s" dur="1s">A</span>'
          '<span begin="1s" dur="1s">B</span></p></body></tt>';
      final line = LyricDocument.parse(input, parser: LyricParser.withTtml())
          .lines
          .single;
      expect(line.words!.map((w) => w.start.inSeconds), [10, 11]);
      expect(line.end!.inSeconds, 12);
    });

    test('malformed XML yields no lines, bad times do not hide valid lines',
        () {
      for (final input in [
        '<tt><p></tt>',
        '<tt',
        '',
        '<?xml version="1.0"?>'
      ]) {
        expect(TtmlParser().parse(input).lines, isEmpty);
        expect(LyricDocument.parse(input, parser: LyricParser.withTtml()).lines,
            isEmpty);
      }
      final lines = LyricDocument.parse('''
<tt><body>
  <p>untimed</p>
  <p begin="bad">invalid</p>
  <p begin="00:60.00">bad clock</p>
  <p begin="1000000000000000000000h">overflow</p>
  <p begin="0" end="bad">valid</p>
</body></tt>''', parser: LyricParser.withTtml()).lines;
      expect(lines.single.text, 'valid');
      expect(lines.single.start, Duration.zero);
      expect(lines.single.end, isNull);
    });
  });
}
