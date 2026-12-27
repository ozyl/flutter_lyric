import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric/src/model/lyric_document.dart'
    show lyricWordOffset;
import 'package:flutter_lyric/src/model/lyric_gap.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LyricParser.withTtml', () {
    test('only an opted-in parser reads timestamp-like TTML text', () {
      const text = '[00:03.50]Count';
      const paragraph = '<p begin="1s">\n$text\n</p>';
      const ns = 'xmlns:t="http://www.w3.org/ns/ttml"';
      for (final source in [
        paragraph,
        '<tt><body><div>$paragraph</div></body></tt>',
        '\uFEFF<?xml version="1.0"?>\n<!-- cue -->\n'
            '<t:tt $ns><t:body><t:p begin="1s">\n$text\n</t:p></t:body></t:tt>',
        "<t:p $ns title='A > B' begin = '1s'>\n$text\n</t:p>",
      ]) {
        expect(LyricDocument.parse(source).lines, isEmpty, reason: source);
        for (final parser in [LyricParser.withTtml(), TtmlParser()]) {
          final line = LyricDocument.parse(source, parser: parser).lines.single;
          expect(line.start, const Duration(seconds: 1));
          expect(line.text, text);
        }
        expect(LyricParser.autoDetect(source).lines, isEmpty);
      }
    });

    test('TTML protects other timing formats and respects custom parsers', () {
      const source = '<?xml version="1.0"?>\n<!DOCTYPE tt>\n<?cue a > b?>\n'
          '<tt><body><p begin="1s">\n[3000,500](3000,500,0)Count\n'
          '</p></body></tt>';
      expect(LyricDocument.parse(source).lines, isEmpty);
      final custom = LyricParser.autoDetect(source, parsers: [YrcParser()]);
      expect(custom.lines.single.start.inSeconds, 3);
    });

    test('similar labels and quoted attributes do not hide LRC rows', () {
      for (final label in [
        '<Intro>',
        '<ttitle>',
        '<p>',
        '<p data-begin="1s">',
        '''<p title=' begin="1s"'>''',
      ]) {
        final input = '$label\n[00:03.50]Count';
        final line = LyricDocument.parse(input).lines.single;
        expect(line.text, 'Count');
        expect(line.start.inMilliseconds, 3500);
      }
    });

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
    test('a delayed first word keeps the Apple Music song clock', () {
      const source = '<tt><body><p begin="1s" dur="8s">'
          '<span begin="2s" end="3s">Alpha</span></p></body></tt>';
      for (final parser in [TtmlParser(), LyricParser.withTtml()]) {
        final line = parser.parse(source).lines.single;
        expect(line.start.inSeconds, 1);
        expect(line.words!.single.start.inSeconds, 2);
        expect(line.words!.single.end!.inSeconds, 3);
      }
    });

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

    test('xml:space preserves line breaks between timed words and offsets', () {
      const input = '<p begin="1s" xml:space="preserve">'
          '<span begin="1s">Hello</span> \n <span begin="2s">world</span></p>';
      final line = TtmlParser().parse(input).lines.single;
      expect(line.text, 'Hello \n world');
      expect(lyricWordOffset(line.text, line.words!.last, 0), 8);
    });

    test('xml:space inherits through containers and resets in nested spans',
        () {
      const source = '<tt xml:space="preserve"><body><div>'
          '<p begin="1s">\n A <span xml:space="default">\n B\n'
          '<span xml:space="preserve">\n C \n</span></span>D\n'
          '<span role="x-translation">\n tr \n</span></p>'
          '<p begin="2s" xml:space="default">\n E\n</p>'
          '<p begin="3s"> \n </p></div></body></tt>';
      final lines = LyricParser.withTtml().parse(source).lines;
      expect(lines.map((l) => l.text), ['\n A B\n C \nD\n', 'E']);
      expect(lines.first.translation, '\n tr \n');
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

    test('timed metadata cannot replace the active lyric or shift indices', () {
      const source = '<tt xmlns="http://www.w3.org/ns/ttml" '
          'xmlns:ext="urn:review"><body><div>'
          '<metadata><ext:p begin="3s">note</ext:p>'
          '<ext:notes><p begin="4s">nested</p></ext:notes></metadata>'
          '<p begin="1s" end="6s">lead</p>'
          '<ext:p begin="5s">extension</ext:p>'
          '<p begin="6s">next</p></div></body></tt>';
      for (final parser in [TtmlParser(), LyricParser.withTtml()]) {
        final doc = LyricDocument.parse(source, parser: parser);
        expect(doc.lines.map((line) => line.text), ['lead', 'next']);
        final controller = LyricController(document: doc);
        addTearDown(controller.dispose);
        controller.setPosition(const Duration(seconds: 5));
        expect(controller.activeLineIndex, 0);
        controller.setPosition(const Duration(seconds: 6));
        expect(controller.activeLineIndex, 1);
      }
    });

    test('bodyless TTML keeps keyed translations and matching namespaces', () {
      const source = '<t:tt xmlns:t="http://www.w3.org/ns/ttml" '
          'xmlns:other="http://www.w3.org/ns/ttml" xmlns:i="urn:extension">'
          '<t:head><t:metadata><t:p begin="0s">credit</t:p>'
          '<i:translation><i:text for="L7">译文</i:text></i:translation>'
          '</t:metadata></t:head>'
          '<i:body><i:p begin="1s">note</i:p></i:body>'
          '<t:div><other:p i:key="L7" begin="1s">A</other:p></t:div>'
          '</t:tt>';
      final line = TtmlParser().parse(source).lines.single;
      expect(line.text, 'A');
      expect(line.translation, '译文');
      const plain = '<tt><head><p begin="0s">credit</p></head>'
          '<p begin="1s">B</p></tt>';
      expect(TtmlParser().parse(plain).lines.single.text, 'B');
      const mixed = '<tt xmlns:t="http://www.w3.org/ns/ttml"><t:body>'
          '<p begin="1s">C</p><t:p begin="2s">D</t:p></t:body></tt>';
      expect(TtmlParser().parse(mixed).lines.map((l) => l.text), ['C', 'D']);
    });

    test('extension spans and breaks do not affect lyrics or translations', () {
      const source = '<tt xmlns="http://www.w3.org/ns/ttml" xmlns:x="urn:ext">'
          '<head><metadata><x:translation><x:text for="L1">'
          '<span>译文</span><x:span>note</x:span><x:br/>'
          '</x:text></x:translation></metadata></head><body>'
          '<p x:key="L1"><span begin="1s" end="2s">A<x:br/>B</span>'
          '<x:span begin="0s" end="5s">note</x:span>'
          '<br/><span begin="2s" end="3s">C</span></p>'
          '<p begin="4s">D<span x:role="x-bg">Echo</span>'
          '<span x:role="x-translation">四<x:br/><x:span>note</x:span></span>'
          '</p></body></tt>';
      final lines = TtmlParser().parse(source).lines;
      expect(lines.map((line) => line.text), ['AB\nC', 'D']);
      expect(lines.map((line) => line.translation), ['译文', '四']);
      final line = lines.first;
      expect(line.start.inSeconds, 1);
      expect(line.end!.inSeconds, 3);
      expect(line.words!.map((word) => word.text), ['AB', 'C']);
      expect(lyricWordOffset(line.text, line.words!.last, 0), 3);
    });

    test('skips auxiliary tracks without losing neighboring main paragraphs',
        () {
      const source = '''
<t:tt xmlns:t="http://www.w3.org/ns/ttml" xmlns:m="http://www.w3.org/ns/ttml#metadata">
  <t:body>
    <t:div m:role="x-main">
      <t:p begin="1s">A</t:p>
      <t:div m:role="x-bg">
        <t:p begin="1s">Echo</t:p>
        <t:div><t:p><t:span begin="2s">More</t:span></t:p></t:div>
      </t:div>
      <t:div role="x-roman"><t:p begin="2s">Roman</t:p></t:div>
      <t:p begin="2s">B<t:span m:role="x-translation">Two</t:span></t:p>
    </t:div>
    <t:div m:role="x-translation">
      <t:div><t:p begin="3s">Translated</t:p></t:div>
    </t:div>
    <t:div><t:p><t:span begin="3s" dur="1s">C</t:span></t:p></t:div>
  </t:body>
</t:tt>''';
      final lines = LyricParser.withTtml().parse(source).lines;
      expect(lines.map((line) => line.text), ['A', 'B', 'C']);
      expect(lines.map((line) => line.start.inSeconds), [1, 2, 3]);
      expect(lines[1].translation, 'Two');
      expect(lines.last.words!.single.text, 'C');
    });

    test('blank paragraphs after filtering do not close an open lyric', () {
      const source = '<tt><body>'
          '<p begin="0s">A</p>'
          '<p begin="0s"> <span role="x-bg">B</span> </p>'
          '<p begin="0s"> <span role="x-translation">T</span> </p>'
          '<p begin="1s"> <span role="x-roman">C</span> </p>'
          '<p><span begin="2s"> </span><br/></p>'
          '<p begin="8s"> B <span begin="8s"> B </span> </p>'
          '</body></tt>';
      final doc = LyricParser.withTtml().parse(source);
      expect(doc.lines.map((line) => line.text), ['A', ' B  B  ']);
      final line = doc.lines.last;
      final word = line.words!.single;
      expect(word.text, ' B ');
      expect(lyricWordOffset(line.text, word, 0), 3);
      expect(
          LyricGapTimeline(doc)
              .at(const Duration(seconds: 6), const LyricCountdown()),
          isNull);
    });

    test('padding around filtered vocals cannot extend a line', () {
      for (final role in ['x-bg', 'x-roman', 'x-translation']) {
        final doc = LyricParser.withTtml().parse('<tt><body>'
            '<p begin="1s" end="3s">Lead<span begin="3s" end="9s">'
            ' <span role="$role">Echo</span> </span></p>'
            '<p begin="10s">C</p></body></tt>');
        final lead = doc.lines.first;
        expect(lead.text, 'Lead  ');
        expect(lead.words, isNull);
        expect(lead.translation, role == 'x-translation' ? 'Echo' : null);
        final gap = LyricGapTimeline(doc)
            .at(const Duration(seconds: 8), const LyricCountdown());
        expect(gap?.start, const Duration(seconds: 3));
        expect(gap?.end, const Duration(seconds: 10));
      }
    });

    test('whitespace inside a timed word keeps the parent and text offsets',
        () {
      const source = '<p begin="1s">A<span begin="1s" end="2s">'
          '<span begin="0s"> </span>B</span>'
          '<span begin="2s" end="3s">C</span></p>';
      final line = TtmlParser().parse(source).lines.single;
      expect(line.text, 'A BC');
      expect(line.words!.map((word) => word.text), [' B', 'C']);
      expect(line.words!.first.start, const Duration(seconds: 1));
      expect(lyricWordOffset(line.text, line.words!.last, 0), 3);
    });

    test('an auxiliary role on the body applies to all child paragraphs', () {
      const source = '<tt><body role="x-bg"><p begin="0s">A</p>'
          '<div><p begin="1s">B</p></div></body></tt>';
      expect(TtmlParser().parse(source).lines, isEmpty);
    });

    test('matches whole role names on containers, paragraphs and spans', () {
      const source = '<tt><body>'
          '<div role="lyrics x-bg"><p begin="0s">Echo</p></div>'
          '<p role=" x-roman " begin="1s">Roman</p>'
          '<p role="x-bg-extra" begin="2s">A<span role=" x-bg ">Echo</span>'
          '<span role="lyrics x-translation">One</span></p></body></tt>';
      final lines = TtmlParser().parse(source).lines;
      expect(lines.map((line) => line.text), ['A']);
      expect(lines.single.translation, 'One');
    });

    test('skips empty and placeholder translations in spans and metadata', () {
      const source = '''
<tt xmlns:i="http://itunes.apple.com/lyric-ttml-extensions" xmlns:m="http://www.w3.org/ns/ttml#metadata">
  <head><metadata><translations><translation>
    <text for="L1"> // </text><text for="L1"> Head </text>
    <text for="L2">Other</text><text for="L3"> </text>
  </translation></translations></metadata></head>
  <body>
    <p i:key="L1" begin="1s">A<span m:role="x-translation"/></p>
    <p i:key="L2" begin="2s">B<span m:role="x-translation"> // </span><span m:role="x-translation"> Inline </span></p>
    <p i:key="L3" begin="3s">C<span m:role="x-translation"> </span></p>
  </body>
</tt>''';
      final doc = LyricParser.withTtml().parse(source);
      expect(doc.lines.map((line) => line.translation),
          [' Head ', ' Inline ', null]);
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

    test('ruby fallback delimiters do not appear in timed text', () {
      const source = '''
<tt xmlns="http://www.w3.org/ns/ttml" xmlns:tts="http://www.w3.org/ns/ttml#styling">
  <body><div><p begin="1s" end="3s">
    <span begin="1s" end="2s" tts:ruby="container"><span tts:ruby="base">時</span><span tts:ruby="delimiter">(</span><span tts:ruby="text">とき</span><span tts:ruby="delimiter">)</span></span>
    <span begin="2s" end="3s">(間)</span>
  </p></div></body>
</tt>''';
      for (final parser in [TtmlParser(), LyricParser.withTtml()]) {
        final line = LyricDocument.parse(source, parser: parser).lines.single;
        expect(line.text, '時(間)');
        final words = line.words!;
        expect(words.map((word) => word.text), ['時', '(間)']);
        expect(lyricWordOffset(line.text, words.last, 0), 1);
        expect(words.last.start, const Duration(seconds: 2));
      }
    });

    test('text around a timed child keeps its parent interval and translation',
        () {
      const source = '<tt><body><p><span begin="1s" end="8s">'
          'A<span begin="3s" end="4s">B</span>C</span></p>'
          '<p begin="10s">D</p></body></tt>';
      for (final parser in [TtmlParser(), LyricParser.withTtml()]) {
        final doc = LyricDocument.parse(source,
            parser: parser, translation: '[00:01]Translation');
        final line = doc.lines.first;
        expect(line.text, 'ABC');
        expect(line.start.inSeconds, 1);
        expect(line.end!.inSeconds, 8);
        expect(line.translation, 'Translation');
        final words = line.words!;
        expect(words.map((w) => w.text), ['A', 'B', 'C']);
        expect(words.map((w) => w.start.inSeconds), [1, 3, 1]);
        expect(words.map((w) => w.end!.inSeconds), [8, 4, 8]);
        expect(
            LyricGapTimeline(doc)
                .at(const Duration(milliseconds: 7500), const LyricCountdown()),
            isNull);
      }
    });

    test('nested timing preserves repeated text, offsets and relative clocks',
        () {
      const source = '<p begin="10s">A<span begin="0s" dur="8s">'
          '<span role="x-bg">echo</span><span>A</span>'
          '<span begin="1s" dur="4s">A<span begin="2s" dur="1s">A</span>A</span>'
          '<br/><span begin="6s" dur="1s">A</span>'
          '<span role="x-translation">tr</span>A</span>A</p>';
      final line = TtmlParser().parse(source).lines.single;
      expect(line.text, 'AAAAA\nAAA');
      expect(line.translation, 'tr');
      final words = line.words!;
      expect(words.map((w) => lyricWordOffset(line.text, w, 0)),
          [1, 2, 3, 4, 6, 7]);
      expect(words.map((w) => w.start.inSeconds), [10, 11, 12, 11, 16, 10]);
      expect(words.map((w) => w.end!.inSeconds), [18, 15, 13, 15, 17, 18]);
      expect(line.end!.inSeconds, 18);
    });

    test('uses the earliest span only when the paragraph start is missing', () {
      const spans = '<span begin="3s" dur="1s">A</span>'
          '<span begin="1s" dur=".5s">B</span>'
          '<span begin="2s" dur=".5s">C</span>';
      const source = '''
<tt><body>
  <p>$spans</p>
  <p begin="0s">$spans</p>
  <p begin="10s">$spans</p>
</body></tt>''';
      final lines = LyricParser.withTtml()
          .parse(
            source,
            translationLyric:
                '[00:00]Zero\n[00:01]Early\n[00:03]Late\n[00:10]Ten',
          )
          .lines;
      expect(lines.map((line) => line.start.inSeconds), [0, 1, 10]);
      expect(lines.map((line) => line.end!.inSeconds), [4, 4, 14]);
      expect(lines.map((line) => line.translation), ['Zero', 'Early', 'Ten']);
      expect(
          lines.map((line) => line.words!.map((word) => word.start.inSeconds)),
          [
            [3, 1, 2],
            [3, 1, 2],
            [13, 11, 12],
          ]);
      for (final line in lines) {
        expect(line.text, 'ABC');
        expect(line.words!.map((word) => word.text), ['A', 'B', 'C']);
      }
    });

    test('duration and end use the same absolute timestamp limit', () {
      final parser = TtmlParser();
      const start = '9007199254s';
      for (final attr in ['dur="1s"', 'end="9007199255s"']) {
        final line = parser.parse('<p begin="$start" $attr>A</p>').lines.single;
        expect(line.end, isNull);
        final timed = parser
            .parse('<p><span begin="$start" $attr>A</span></p>')
            .lines
            .single;
        expect(timed.words!.single.end, isNull);
        expect(timed.end, isNull);
      }
      final exact =
          parser.parse('<p begin="$start" dur=".740991s">A</p>').lines.single;
      expect(exact.end!.inMicroseconds, 9007199254740991);
    });

    test('relative times outside the limit do not change the text', () {
      final line = TtmlParser()
          .parse('<p begin="9007199254s">'
              '<span begin="1s">A</span><span begin=".1s" dur=".2s">B</span>'
              '<span begin=".5s" end="1s">C</span></p>')
          .lines
          .single;
      expect(line.text, 'ABC');
      expect(line.words!.map((word) => word.text), ['B', 'C']);
      expect(lyricWordOffset(line.text, line.words!.first, 0), 1);
      expect(line.words!.first.end!.inMicroseconds, 9007199254300000);
      expect(line.words!.last.end, isNull);
      expect(line.end, isNull);
    });

    test('only a strictly later adjacent start closes an open span', () {
      final lines = TtmlParser().parse('''
<tt><body>
  <p><span begin="1s">A</span><span begin="2s" end="3s">B</span></p>
  <p><span begin="4s">A</span><span begin="4s" end="5s">B</span></p>
  <p end="12s"><span begin="10s">A</span><span begin="8s" end="9s">B</span></p>
</body></tt>''').lines;
      expect(lines.map((line) => line.end?.inSeconds), [3, null, 12]);
      expect(lines.map((line) => line.words!.first.end), everyElement(isNull));
    });

    test('a long overlapping span keeps the countdown hidden', () {
      const source =
          '<tt><body><p begin="0s"><span begin="0s" end="8s">A</span>'
          '<span begin="1s" end="2s">B</span></p><p begin="9s">C</p></body></tt>';
      final doc = LyricParser.withTtml().parse(source);
      expect(doc.lines.first.end, const Duration(seconds: 8));
      expect(
          LyricGapTimeline(doc)
              .at(const Duration(seconds: 7), const LyricCountdown()),
          isNull);
    });

    test('infers relative span ends only when the paragraph has no boundary',
        () {
      const spans = '<span begin="0s" dur="8s">A</span>'
          '<span begin="1s" dur="1s">B</span>';
      final lines = TtmlParser().parse('''
<tt><body>
  <p begin="10s">$spans</p>
  <p begin="20s" end="24s">$spans</p>
  <p begin="30s" dur="5s">$spans</p>
  <p begin="40s">$spans<span begin="3s">C</span></p>
</body></tt>''').lines;
      expect(lines.map((line) => line.end?.inSeconds), [18, 24, 35, null]);
      expect(lines.last.words!.last.end, isNull);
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

    test('out-of-range XML references never throw during detection or parsing',
        () {
      for (final parser in [TtmlParser(), LyricParser.withTtml()]) {
        for (final ref in ['&#x110000;', '&#9999999999999999999999999999;']) {
          for (final source in [
            '<tt title="$ref"><body><p begin="1s">A</p></body></tt>',
            '<p begin="1s">A$ref</p>',
          ]) {
            // Older xml releases reject these, newer ones keep literal text.
            expect(() => parser.canParse(source), returnsNormally);
            final lines = parser.parse(source).lines;
            if (lines.isNotEmpty) expect(lines.single.text, startsWith('A'));
          }
        }
        expect(parser.parse('<p begin="1s">&#x41;&#66;</p>').lines.single.text,
            'AB');
      }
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
