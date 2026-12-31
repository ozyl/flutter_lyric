import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/widgets.dart';
import '../model/lyric_document.dart';
import '../preset/lyric_effects.dart';

/// Cached shaped word/grapheme slices, allocated only for painted effects.
class ResolvedWordStyle {
  final TextStyle text;
  final TextStyle translation;
  final TextDirection direction;
  final TextAlign textAlign;
  final double textScale;
  final Locale? locale;
  final LyricWordEffects effects;
  final double translationSpacing;
  const ResolvedWordStyle(
      {required this.text,
      required this.translation,
      required this.direction,
      required this.textAlign,
      required this.textScale,
      required this.locale,
      required this.effects,
      required this.translationSpacing});
}

class LyricWordSegment {
  final int startOffset;
  final int endOffset;
  final Duration start;
  final Duration end;
  final List<ui.TextBox> boxes;
  final List<Rect> clips;
  final bool canJoin;
  late final Path clipPath = _pathFor(clips);
  late final Rect bounds = _boundsFor(clips);
  late final double highlightWidth =
      boxes.fold<double>(0, (sum, box) => sum + box.right - box.left);
  LyricWordSegment(this.startOffset, this.endOffset, this.start, this.end,
      this.boxes, this.clips,
      {this.canJoin = false});

  double progress(Duration position) => position < start
      ? 0
      : end <= start
          ? 1
          : ((position - start).inMicroseconds / (end - start).inMicroseconds)
              .clamp(0.0, 1.0);
}

class LyricWordLine {
  final LyricLine source;
  final ResolvedWordStyle style;
  final double width;
  final Duration? nextLineStart;
  late final TextPainter text;
  final bool _ownsParagraphs;
  final StrutStyle? _strut;
  LyricWordLine? _spaced;
  TextPainter? translation;
  TextPainter? _mask;
  List<LyricWordSegment>? _segments;
  List<LyricWordCharacter>? _characters;
  late final _LyricWordClips _clipGeometry = _LyricWordClips(text, source.text);
  // A row shares one clip edge across all its runs, including bidi text.
  // Resolve it once, without scanning the paragraph for every floating glyph.
  List<ui.LineMetrics> get rows => _clipGeometry.rows;
  bool get hasOverlappingRows => _clipGeometry.rowLayout.overlap;
  late final Map<double, int> _rowByTop = {
    for (var i = 0; i < rows.length; i++) _clipGeometry._rowClips[i].top: i
  };
  int rowForClip(Rect clip) => _rowByTop[clip.top] ?? 0;
  late final Rect paintBounds =
      (Offset.zero & text.size).inflate(text.preferredLineHeight);
  late final Path wordCutouts = _cutouts(segments.map((s) => s.clips));
  late final Path characterCutouts = _cutouts(characters.map((c) => c.clips));
  late final double height;
  late final double translationY;

  LyricWordLine(this.source, this.style, this.width, this.nextLineStart,
      {TextPainter? paragraph, TextPainter? translationParagraph})
      : _strut = null,
        _ownsParagraphs = paragraph == null {
    text =
        paragraph ?? _painter(TextSpan(text: source.text, style: style.text));
    // A borrowed paragraph may belong to a main-text-only view, even when
    // the source document also contains a translation.
    if (_ownsParagraphs && source.translation?.isNotEmpty == true) {
      translation = translationParagraph ??
          _painter(
              TextSpan(text: source.translation, style: style.translation));
    } else if (translationParagraph?.text != null) {
      translation = translationParagraph;
    }
    translationY = style.effects.extent +
        text.height +
        // Float can move below the resting baseline, even with Word Pop off.
        style.effects.floatAmplitude +
        (translation == null ? 0 : style.translationSpacing);
    height = translationY + (translation?.height ?? 0);
  }

  // Give each row its own transparent gutter, without splitting the string
  // or changing shaping, soft breaks, justification or bidi order. Only the
  // paint copy uses the strut. The view still measures the original paragraph.
  LyricWordLine._spaced(LyricWordLine line)
      : source = line.source,
        style = line.style,
        width = line.width,
        nextLineStart = line.nextLineStart,
        _ownsParagraphs = true,
        _strut =
            StrutStyle.fromTextStyle(line.style.text, height: 1.5, leading: 1) {
    text = _painter(line.text.text!);
    translationY = text.height;
    height = text.height;
  }

  LyricWordLine get spaced {
    final result = _spaced ??= LyricWordLine._spaced(this);
    // Untimed text follows paint-only color changes on a borrowed paragraph.
    if (!identical(result.text.text, text.text)) {
      result.text.text = text.text;
      result.text.layout(maxWidth: width);
    }
    return result;
  }

  Rect rowBounds(int row) {
    final clip = _clipGeometry._rowClips[row];
    return Rect.fromLTRB(
        paintBounds.left, clip.top, paintBounds.right, clip.bottom);
  }

  // The engine positions glyphs on rounded alphabetic baselines. LineMetrics
  // includes the rounding of the line height, which can differ with a strut.
  late final double _baselineOffset =
      text.computeDistanceToActualBaseline(TextBaseline.alphabetic) -
          rows.first.baseline;
  double paintBaseline(int row) =>
      (rows[row].baseline + _baselineOffset).roundToDouble();

  // A word spanning a soft wrap keeps a single reading-order highlight.
  late final List<List<LyricWordSegment>> segmentsByRow = _groupSegments();

  List<List<LyricWordSegment>> _groupSegments() {
    final groups = List.generate(rows.length, (_) => <LyricWordSegment>[]);
    for (final segment in segments) {
      for (final clip in segment.clips) {
        final group = groups[rowForClip(clip)];
        if (group.isEmpty || group.last != segment) group.add(segment);
      }
    }
    return groups;
  }

  TextPainter _painter(InlineSpan span) => TextPainter(
        text: span,
        strutStyle: _strut,
        textDirection: style.direction,
        textAlign: style.textAlign,
        // ignore: deprecated_member_use
        textScaleFactor: style.textScale,
        locale: style.locale,
      )..layout(maxWidth: width);

  TextPainter get mask => _mask ??= _painter(TextSpan(
      text: source.text,
      style: style.text
          .copyWith(foreground: Paint()..color = const Color(0xFFFFFFFF))));

  bool get debugSegmentsComputed => _segments != null;
  bool get debugMaskComputed => _mask != null;
  bool get charactersReady => _characters != null;
  bool get debugCharactersComputed => charactersReady;
  List<LyricWordSegment> get segments => _segments ??= _computeSegments();
  List<LyricWordCharacter> get characters =>
      _characters ??= _computeCharacters();

  Path _cutouts(Iterable<List<Rect>> slices) {
    final path = Path()..fillType = PathFillType.evenOdd;
    path.addRect(paintBounds);
    for (final clips in slices) {
      for (final clip in clips) {
        path.addRect(clip);
      }
    }
    return path;
  }

  List<LyricWordCharacter> _computeCharacters() {
    final result = <LyricWordCharacter>[];
    final timing = segments;
    // Simulated segments already span exactly one grapheme each. Reuse their
    // offsets as well as their clips instead of splitting the string again.
    if (timing.isNotEmpty && source.words?.isNotEmpty != true) {
      for (final segment in timing) {
        result.add(LyricWordCharacter(result.length, segment.startOffset,
            segment.endOffset, segment.clips, segment));
      }
      return result;
    }
    var offset = 0;
    var segmentIndex = 0;
    for (final cluster in source.text.characters) {
      final end = offset + cluster.length;
      while (segmentIndex < timing.length &&
          timing[segmentIndex].endOffset <= offset) {
        segmentIndex++;
      }
      final segment = segmentIndex < timing.length &&
              timing[segmentIndex].startOffset <= offset &&
              timing[segmentIndex].endOffset >= end
          ? timing[segmentIndex]
          : null;
      // Larger timed words still need per-character boxes.
      final clips = segment != null &&
              segment.startOffset == offset &&
              segment.endOffset == end
          ? segment.clips
          : text
              .getBoxesForSelection(
                  TextSelection(baseOffset: offset, extentOffset: end))
              .map(_clipGeometry.clipFor)
              .toList();
      result
          .add(LyricWordCharacter(result.length, offset, end, clips, segment));
      offset = end;
    }
    return result;
  }

  List<ui.TextBox> _wordBoxes(int begin, String part) {
    final boxes = text.getBoxesForSelection(
        TextSelection(baseOffset: begin, extentOffset: begin + part.length));
    if (boxes.length < 2 ||
        !boxes.any((box) => box.direction == TextDirection.rtl)) {
      return boxes;
    }
    // A visual box may merge logically separate runs (A and 12 in Aא12).
    // Read graphemes from the shaped paragraph in source order and coalesce
    // only neighbors that also touch in their direction of advance.
    final ordered = <ui.TextBox>[];
    var start = begin;
    var end = begin;
    for (final cluster in part.characters) {
      end += cluster.length;
      final glyphs = text.getBoxesForSelection(
          TextSelection(baseOffset: start, extentOffset: end));
      // A partial ligature may have no selection until the full glyph is in
      // range. Keep its start for the next grapheme.
      if (glyphs.isEmpty) continue;
      start = end;
      for (final box in glyphs) {
        if (ordered.isNotEmpty) {
          final last = ordered.last;
          if (last.direction == box.direction &&
              last.top == box.top &&
              last.bottom == box.bottom &&
              last.end == box.start) {
            ordered.last = ui.TextBox.fromLTRBD(
                math.min(last.left, box.left),
                box.top,
                math.max(last.right, box.right),
                box.bottom,
                box.direction);
            continue;
          }
        }
        ordered.add(box);
      }
    }
    return ordered;
  }

  List<LyricWordSegment> _computeSegments() {
    final result = <LyricWordSegment>[];
    void add(int begin, String part, Duration start, Duration finish) {
      final end = begin + part.length;
      final selection = _wordBoxes(begin, part);
      final clips = selection.map(_clipGeometry.clipFor).toList();
      // Retain the original mask for overhang, but do not let invisible
      // whitespace at a soft wrap advance the highlight.
      // A standalone space (including simulated timing) has no glyph whose
      // progress could change, and must keep its original mask geometry.
      final trimmed = part.trim();
      final boxes = trimmed.isNotEmpty && part.contains(_whitespace)
          ? selection
              .map((box) => visibleLyricBox(_clipGeometry.rows, box))
              .toList()
          : selection;
      result.add(LyricWordSegment(begin, end, start, finish, boxes, clips,
          canJoin: clips.length == 1 &&
              !clips.single.isEmpty &&
              trimmed.length == part.length));
    }

    final words = source.words;
    final header = source.end;
    final inferredEnd =
        header != null && header >= source.start ? header : nextLineStart;
    if (words != null && words.isNotEmpty) {
      var offset = 0;
      for (var i = 0; i < words.length; i++) {
        final word = words[i];
        if (word.text.isEmpty) continue;
        final begin = lyricWordOffset(source.text, word, offset);
        if (begin < 0) continue;
        offset = begin + word.text.length;
        final end = resolvedWordEnd(source, i, nextLineStart);
        add(begin, word.text, word.start, end);
      }
    } else if (style.effects.simulateTiming &&
        inferredEnd != null &&
        inferredEnd > source.start) {
      final clusters = source.text.characters.toList();
      final duration = (inferredEnd - source.start).inMicroseconds;
      var offset = 0;
      for (var i = 0; i < clusters.length; i++) {
        add(
            offset,
            clusters[i],
            source.start +
                Duration(microseconds: duration * i ~/ clusters.length),
            source.start +
                Duration(microseconds: duration * (i + 1) ~/ clusters.length));
        offset += clusters[i].length;
      }
    }
    return result;
  }

  void dispose() {
    _spaced?.dispose();
    if (_ownsParagraphs) {
      text.dispose();
      translation?.dispose();
    }
    _mask?.dispose();
  }
}

/// A grapheme keeps emoji/combining marks together while retaining the original
/// shaped paragraph. Several characters may share a single timed word.
class LyricWordCharacter {
  final int ordinal;
  final int startOffset;
  final int endOffset;
  final List<Rect> clips;
  final LyricWordSegment? segment;
  late final Path clipPath = _pathFor(clips);
  late final Rect bounds = _boundsFor(clips);
  LyricWordCharacter(
      this.ordinal, this.startOffset, this.endOffset, this.clips, this.segment);

  void clip(Canvas canvas) {
    if (clips.length == 1) {
      canvas.clipRect(clips.first, doAntiAlias: false);
    } else {
      canvas.clipPath(clipPath, doAntiAlias: false);
    }
  }

  // Cache this slice's ranges in the word's highlight reading order. This
  // keeps wrapped/RTL words aligned with the painter without reshaping text.
  late final List<_HighlightSpan> _highlightSpans = _computeHighlightSpans();

  List<_HighlightSpan> _computeHighlightSpans() {
    final word = segment;
    if (word == null) return const [];
    final result = <_HighlightSpan>[];
    var offset = 0.0;
    for (var i = 0; i < word.boxes.length; i++) {
      final box = word.boxes[i];
      final width = box.right - box.left;
      for (final clip in clips) {
        if (!word.clips[i].overlaps(clip)) continue;
        final left = math.max(box.left, clip.left);
        final right = math.min(box.right, clip.right);
        if (right <= left) continue;
        final rtl = box.direction == TextDirection.rtl;
        result.add(_HighlightSpan(
            offset + (rtl ? box.right - right : left - box.left),
            offset + (rtl ? box.right - left : right - box.left)));
      }
      offset += width;
    }
    return result;
  }

  /// Smoothly engages float as the highlight (including its tail) crosses
  /// this grapheme. Unmatched characters in a timed line remain still.
  double highlightProgress(Duration position, double tailFadeWidth) {
    final word = segment;
    if (word == null) return 0;
    final progress = word.progress(position);
    if (progress <= 0) return 0;
    if (progress >= 1) return 1;
    final front = progress * (word.highlightWidth + tailFadeWidth);
    var amount = 0.0, width = 0.0;
    for (final span in _highlightSpans) {
      final extent = span.end - span.start;
      final t =
          ((front - span.start) / (extent + tailFadeWidth)).clamp(0.0, 1.0);
      amount += extent * t * t * (3 - 2 * t);
      width += extent;
    }
    return width > 0 ? amount / width : 0;
  }
}

class _HighlightSpan {
  final double start;
  final double end;
  const _HighlightSpan(this.start, this.end);
}

Path _pathFor(List<Rect> clips) {
  final path = Path();
  for (final clip in clips) {
    path.addRect(clip);
  }
  return path;
}

Rect _boundsFor(List<Rect> clips) =>
    clips.isEmpty ? Rect.zero : clips.reduce((a, b) => a.expandToInclude(b));

final _whitespace = RegExp(r'\s');

ui.TextBox visibleLyricBox(List<ui.LineMetrics> rows, ui.TextBox box) {
  if (rows.isEmpty) return box;
  final row = rows[lyricRowForBox(rows, box)];
  final right = row.left + row.width;
  if (box.left >= row.left && box.right <= right) return box;
  return ui.TextBox.fromLTRBD(box.left.clamp(row.left, right), box.top,
      box.right.clamp(row.left, right), box.bottom, box.direction);
}

int lyricRowForBox(List<ui.LineMetrics> rows, ui.TextBox box) {
  var nearest = 0;
  var distance = double.infinity;
  for (var i = 0; i < rows.length; i++) {
    final center = rows[i].baseline + (rows[i].descent - rows[i].ascent) / 2;
    final d = ((box.top + box.bottom) / 2 - center).abs();
    if (d < distance) {
      nearest = i;
      distance = d;
    }
  }
  return nearest;
}

class _LyricWordClips {
  final TextPainter text;
  final List<ui.LineMetrics> rows;
  final List<ui.TextBox> fullBoxes;
  late final rowLayout = _computeRowClips();
  List<Rect> get _rowClips => rowLayout.clips;
  _LyricWordClips(this.text, String content)
      : rows = text.computeLineMetrics(),
        fullBoxes = text.getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: content.length));

  ({List<Rect> clips, bool overlap}) _computeRowClips() {
    final runs = List<Rect?>.filled(rows.length, null);
    for (final box in fullBoxes) {
      final row = lyricRowForBox(rows, box);
      final rect = box.toRect();
      runs[row] = runs[row]?.expandToInclude(rect) ?? rect;
    }
    final pad = text.preferredLineHeight;
    var top = -pad;
    var overlap = false;
    final clips = List<Rect>.generate(rows.length, (row) {
      final run = runs[row];
      var bottom = text.height + pad;
      if (row + 1 < rows.length) {
        final current = rows[row];
        final next = rows[row + 1];
        final below = runs[row + 1];
        if (run != null && below != null && run.bottom > below.top) {
          overlap = true;
        }
        bottom =
            (current.baseline + current.descent + next.baseline - next.ascent) /
                2;
        // Tight line heights can put the layout edge through a descender.
        // Split the gap between font boxes when one exists. Overlapping
        // boxes include unused font space, so moving all the way to the
        // padded descent can lift the top of the next row's f or i.
        if (run != null && bottom < run.bottom + 1) {
          var edge = run.bottom + 1;
          if (below != null) {
            edge = below.top >= run.bottom
                ? (run.bottom + below.top) / 2
                : (bottom + edge) / 2;
          }
          bottom = math.max(bottom, math.min(edge, next.baseline));
        }
      }
      final clip = Rect.fromLTRB(run?.left ?? double.infinity, top,
          run?.right ?? double.negativeInfinity, bottom);
      // Use one shared edge so cutouts never overlap or leave a gap.
      top = bottom;
      return clip;
    });
    return (clips: clips, overlap: overlap);
  }

  Rect clipFor(ui.TextBox box) {
    final pad = text.preferredLineHeight;
    if (rows.isEmpty) return box.toRect().inflate(pad);
    final row = _rowClips[lyricRowForBox(rows, box)];
    // Include the current box as before, even for shaping runs that were not
    // present in the full selection (or rows containing only a line break).
    final left = math.min(box.left, row.left);
    final right = math.max(box.right, row.right);
    return Rect.fromLTRB(box.left <= left ? left - pad : box.left, row.top,
        box.right >= right ? right + pad : box.right, row.bottom);
  }
}
