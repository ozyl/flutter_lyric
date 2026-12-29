// @dart=3.8

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_lyric/flutter_lyric.dart';

import 'studio_localizations.dart';

class DemoSong {
  const DemoSong({
    required this.title,
    required this.artist,
    required this.assetPrefix,
    this.coverAsset,
  });

  final String title;
  final StudioText artist;
  final String assetPrefix;
  final String? coverAsset;

  String get audioAsset => '$assetPrefix.mp3';

  Future<LyricDocument> loadLyrics() => loadBundledLyrics(assetPrefix);
}

const beyondTheMirror = DemoSong(
  title: 'Beyond the Mirror',
  artist: StudioText('Generated with Gemini', '使用 Gemini 生成'),
  assetPrefix: 'assets/beyond_the_mirror',
);

/// Loads the QRC, translation and vocal-start metadata with one prefix.
/// `startTs` is an optional non-negative millisecond value on the lyric timeline.
Future<LyricDocument> loadBundledLyrics(
  String assetPrefix, {
  AssetBundle? bundle,
}) async {
  final assets = bundle ?? rootBundle;
  final lyrics = await Future.wait([
    assets.loadString('$assetPrefix.qrc'),
    assets.loadString('$assetPrefix.trans.lrc'),
    assets.loadString('$assetPrefix.meta.json'),
  ]);
  final metadata = jsonDecode(lyrics[2]);
  if (metadata is! Map<String, dynamic>) {
    throw FormatException('$assetPrefix.meta.json must contain a JSON object.');
  }
  final startTs = metadata['startTs'];
  if (startTs != null && (startTs is! int || startTs < 0)) {
    throw FormatException(
      '$assetPrefix.meta.json startTs must be a non-negative integer or null.',
    );
  }
  return LyricDocument.parse(
    lyrics[0],
    translation: lyrics[1],
    vocalStart: startTs is int ? Duration(milliseconds: startTs) : null,
  );
}
