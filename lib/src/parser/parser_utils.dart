import 'dart:convert';

import '../model/lyric_document.dart' show LyricTag;

String stripLyricBom(String source) =>
    source.startsWith('\uFEFF') ? source.substring(1) : source;

// Preserve spaces in lyric text and timed words while removing CR/LF endings.
Iterable<String> splitLyricLines(String source) =>
    LineSplitter.split(stripLyricBom(source));

/// 解析标签，不是标签返回 null。
LyricTag? extractLyricTag(String line) {
  final match = RegExp(r'^\[(\D*?):(.*?)\]').firstMatch(line);
  if (match == null) return null;
  return LyricTag(tag: match.group(1)!, value: match.group(2)!);
}
