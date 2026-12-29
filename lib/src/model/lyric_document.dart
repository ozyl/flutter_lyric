import '../parser/lyric_parser.dart';

/// Immutable, time-ordered lyrics. Times use the lyric timeline; [offset] is
/// added to the player's position before looking up the active line.
class LyricDocument {
  final Map<String, String> tags;
  final List<LyricLine> lines;
  final Duration offset;

  /// Start of the first sung lyric on the lyric timeline, when supplied by the
  /// provider (for example QQ Music's `startTs`, in milliseconds).
  ///
  /// Countdown detection treats earlier entries as intro credits, regardless
  /// of their durations. The intro spans zero to the first sung line's start
  /// so credit time can supply the full countdown duration. Intros shorter
  /// than that duration remain hidden. Entries and word timing are unchanged.
  /// Null uses the normal gap detection from the first non-empty entry.
  final Duration? vocalStart;

  LyricDocument({
    required List<LyricLine> lines,
    Map<String, String> tags = const {},
    Duration? offset,
    this.vocalStart,
  })  : tags = Map.unmodifiable(tags),
        lines = _ordered(lines),
        offset = offset ??
            Duration(milliseconds: int.tryParse(tags['offset'] ?? '') ?? 0) {
    if (vocalStart?.isNegative ?? false) {
      throw ArgumentError.value(
          vocalStart, 'vocalStart', 'Must be non-negative.');
    }
  }

  factory LyricDocument.parse(String text,
      {String? translation, LyricParser? parser, Duration? vocalStart}) {
    final document = parser == null
        ? LyricParser.autoDetect(text, translationLyric: translation)
        : parser.parse(text, translationLyric: translation);
    return vocalStart == null
        ? document
        : document.copyWith(vocalStart: vocalStart);
  }

  static List<LyricLine> _ordered(List<LyricLine> lines) {
    final indexed = lines.asMap().entries.toList()
      ..sort((a, b) {
        final order = a.value.start.compareTo(b.value.start);
        return order == 0 ? a.key.compareTo(b.key) : order;
      });
    return List.unmodifiable(indexed.map((entry) => entry.value));
  }

  LyricDocument copyWith({
    List<LyricLine>? lines,
    Map<String, String>? tags,
    Duration? offset,
    Duration? vocalStart,
    bool clearVocalStart = false,
  }) {
    if (clearVocalStart && vocalStart != null) {
      throw ArgumentError('Cannot set and clear vocalStart together.');
    }
    return LyricDocument(
      lines: lines ?? this.lines,
      tags: tags ?? this.tags,
      offset: offset ?? this.offset,
      vocalStart: clearVocalStart ? null : vocalStart ?? this.vocalStart,
    );
  }

  String get title => tags['ti'] ?? '';
  String get artist => tags['ar'] ?? '';
  String get album => tags['al'] ?? '';
  String get by => tags['by'] ?? '';

  @override
  String toString() => 'LyricDocument(${lines.length} lines, offset: $offset)';
}

/// One lyric entry; it may wrap visually and may contain a translation.
class LyricLine {
  final Duration start;
  final Duration? end;
  final String text;
  final String? translation;
  final List<LyricWord>? words;

  LyricLine({
    required this.start,
    required this.text,
    this.end,
    this.translation,
    List<LyricWord>? words,
  }) : words = words == null ? null : List.unmodifiable(words);

  @override
  String toString() => 'LyricLine(start: $start, text: $text)';
}

// A view can hide a translation without removing its timestamp or changing
// which line the shared controller selects.
bool hasLyricText(LyricLine line, {required bool showTranslation}) =>
    line.text.trim().isNotEmpty ||
    (showTranslation && line.translation?.trim().isNotEmpty == true);

// The controller's upper-bound lookup selects only this entry for playback.
bool isLastAtTimestamp(List<LyricLine> lines, int index) =>
    index + 1 == lines.length || lines[index].start != lines[index + 1].start;

/// A timed word or syllable. Both times are relative to the complete document.
class LyricWord {
  final String text;
  final Duration start;
  final Duration? end;

  const LyricWord({required this.text, required this.start, this.end});

  @override
  String toString() => 'LyricWord($text, $start–$end)';
}

/// A parser can distinguish a timed substring from identical untimed text.
/// Keep this hint internal so ordinary words need no additional storage.
class PositionedLyricWord extends LyricWord {
  final int textOffset;

  const PositionedLyricWord({
    required this.textOffset,
    required String text,
    required Duration start,
    Duration? end,
  }) : super(text: text, start: start, end: end);
}

// Text order can differ from playback order. An open word needs a later
// boundary, while an explicit zero duration means an instant highlight.
Duration? lyricWordEnd(LyricWord word, Duration? nextStart) {
  final end = word.end;
  if (end != null && end >= word.start) return end;
  return nextStart != null && nextStart > word.start ? nextStart : null;
}

// A QRC header can end before the last sung word, and overlapping words
// can finish out of text order. An open word needs a strictly later end,
// even when the preceding word finishes exactly as it starts.
({Duration? end, Duration fallbackStart}) lyricEnding(LyricLine line) {
  var end = line.end ?? line.start;
  var fallbackStart = line.start;
  for (final word in line.words ?? const <LyricWord>[]) {
    final wordEnd = lyricWordEnd(word, null);
    if (wordEnd == null) {
      if (word.start > fallbackStart) fallbackStart = word.start;
    } else if (wordEnd > end) {
      end = wordEnd;
    }
  }
  return (end: end > fallbackStart ? end : null, fallbackStart: fallbackStart);
}

// Resolve open words identically for the countdown and both paint paths.
// Only the next distinct line bounds this line. If it has already started,
// a word with no later boundary highlights instantly.
Duration resolvedWordEnd(LyricLine line, int index, Duration? nextLine) {
  final words = line.words!;
  final word = words[index];
  final next = index + 1 < words.length ? words[index + 1].start : null;
  final timedEnd = lyricWordEnd(word, next);
  if (timedEnd != null) return timedEnd;
  final header = line.end;
  if (header != null && header > line.start && header > word.start) {
    return header;
  }
  return nextLine != null && nextLine > word.start ? nextLine : word.start;
}

int lyricWordOffset(String text, LyricWord word, int from) {
  // Apps can reuse a parsed word in a different line.
  if (word is PositionedLyricWord &&
      word.textOffset >= from &&
      word.textOffset <= text.length &&
      text.startsWith(word.text, word.textOffset)) {
    return word.textOffset;
  }
  return text.indexOf(word.text, from);
}
