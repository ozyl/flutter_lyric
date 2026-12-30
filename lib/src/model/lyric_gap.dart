import 'lyric_document.dart';
import '../preset/lyric_countdown.dart';

/// A silent interval identified by timing or an explicit vocal-start hint.
/// Never estimates singing duration from text.
class LyricGap {
  final Duration start;
  final Duration end;
  final int nextIndex;
  final bool isIntro;
  final bool hasCredits;

  const LyricGap(this.start, this.end, this.nextIndex, this.isIntro,
      {this.hasCredits = false});

  bool isEnabledBy(LyricCountdown config) =>
      config.enabled &&
      config.dotDuration > Duration.zero &&
      end - start >= config.dotDuration;

  Duration displayStart(LyricCountdown config) {
    // Only intro credits have content to show before the final pulse.
    if (!hasCredits) return start;
    final from = end - config.dotDuration - config.breathDuration;
    return from < start ? start : from;
  }

  double dotProgress(Duration position, LyricCountdown config) =>
      (1 - (end - position).inMicroseconds / config.dotDuration.inMicroseconds)
          .clamp(0.0, 1.0)
          .toDouble();
}

class LyricGapTimeline {
  final List<LyricGap> gaps;
  LyricGapTimeline(LyricDocument? document,
      {bool showTranslation = true, bool activeOnly = false})
      : gaps = _findGaps(document, showTranslation, activeOnly);

  static bool _hasWords(LyricLine line) =>
      line.words?.any((word) => word.text.trim().isNotEmpty) ?? false;

  static bool _hasText(LyricLine line) =>
      hasLyricText(line, showTranslation: true) || _hasWords(line);

  static List<LyricGap> _findGaps(
      LyricDocument? document, bool showTranslation, bool activeOnly) {
    final lines = document?.lines ?? const <LyricLine>[];
    var first = 0;
    var hasCredits = false;
    final vocalStart = document?.vocalStart;
    if (vocalStart != null) {
      // Match the source before applying view preferences. Hiding an exact
      // match must not make a nearby credit count as the first vocal.
      first = lines
          .indexWhere((line) => line.start == vocalStart && _hasText(line));
      // LRC exports can truncate millisecond starts to centiseconds. Locate
      // that same first sung line without mistaking it for an intro credit.
      if (first < 0) {
        final earliestStart = vocalStart - const Duration(milliseconds: 9);
        first = lines.indexWhere(
            (line) => line.start >= earliestStart && _hasText(line));
      }
      if (first < 0) return const [];
      // Don't flash the first lyric before a later credit. Only count
      // entries that this view can actually show.
      for (var i = 0; i < first; i++) {
        if ((!activeOnly || isLastAtTimestamp(lines, i)) &&
            hasLyricText(lines[i], showTranslation: showTranslation)) {
          hasCredits = true;
          break;
        }
      }
    }
    final result = <LyricGap>[];
    // Credits describe the intro, not singing. Their starts and ends must not
    // shorten an explicitly identified intro or affect countdown eligibility.
    var occupiedUntil = Duration.zero;
    var hadLyrics = false;
    while (first < lines.length) {
      final start = lines[first].start;
      var last = first;
      while (!isLastAtTimestamp(lines, last)) {
        last++;
      }
      final next = last + 1 < lines.length ? lines[last + 1].start : start;
      final previousEnd = occupiedUntil;
      int? target;
      for (var i = first; i <= last; i++) {
        final line = lines[i];
        final visible = hasLyricText(line, showTranslation: showTranslation);
        if (!visible && !_hasWords(line)) continue;
        // A list shows all rows. A single-line view only shows the last
        // entry, even if an earlier entry at this timestamp has text.
        if (!activeOnly || (i == last && visible)) {
          target ??= i;
        } else if ((line.end ?? start) <= start && !_hasWords(line)) {
          // Do not extend a skipped LRC cue to the next timestamp. Known
          // line and word ends still constrain the next silent interval.
          continue;
        }
        final end = _vocalEnd(line, next);
        if (end > occupiedUntil) occupiedUntil = end;
      }
      if (target != null && start > previousEnd) {
        result.add(LyricGap(previousEnd, start, target, !hadLyrics,
            hasCredits: !hadLyrics && hasCredits));
      }
      if (target != null || occupiedUntil > previousEnd) hadLyrics = true;
      first = last + 1;
    }
    return result;
  }

  // A header can end before a sung word. Keep the original timestamps for
  // playback, but count silence only after every known vocal has finished.
  static Duration _vocalEnd(LyricLine line, Duration nextStart) {
    final header = line.end;
    final lineEnd = header != null && header >= line.start ? header : null;
    final words = line.words;
    if (words == null || words.isEmpty) return lineEnd ?? nextStart;
    var latest = lineEnd;
    for (var i = 0; i < words.length; i++) {
      final end = resolvedWordEnd(line, i, nextStart);
      if (latest == null || end > latest) latest = end;
    }
    return latest == null || latest < line.start ? nextStart : latest;
  }

  /// The preview already on screen immediately before a cue. A blank or a
  /// credit can also fall inside that interval, before the previewed lyric.
  LyricGap? before(Duration cue, LyricCountdown config) =>
      at(cue - const Duration(microseconds: 1), config);

  LyricGap? at(Duration position, LyricCountdown config) {
    if (!config.enabled) return null;
    var low = 0;
    var high = gaps.length;
    while (low < high) {
      final mid = low + ((high - low) >> 1);
      if (gaps[mid].end <= position) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    if (low == gaps.length) return null;
    final gap = gaps[low];
    if (!gap.isEnabledBy(config) || position < gap.displayStart(config)) {
      return null;
    }
    return gap;
  }
}
