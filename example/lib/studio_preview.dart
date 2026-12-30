// @dart=3.8

import 'package:flutter_lyric/flutter_lyric.dart';

/// A line-timed preview that shares the host clock without editing its lyrics.
class StudioPreview {
  StudioPreview(this.parent) {
    parent.addListener(_sync);
    _sync();
  }

  final LyricController parent;
  final controller = LyricController();
  LyricDocument? _original;

  void _sync() {
    // Share play/pause events. Only the controller with a mounted view
    // samples the clock on every frame. Manual positions remain manual.
    controller.progressSource = parent.progressSource;
    if (parent.progressSource == null) controller.setPosition(parent.position);
    if (controller.timeOffset != parent.timeOffset) {
      controller.timeOffset = parent.timeOffset;
    }
    final document = parent.document;
    if (!identical(document, _original)) {
      _original = document;
      if (document == null) {
        controller.clear();
      } else {
        controller.loadDocument(
          document.copyWith(
            lines: document.lines
                .map(
                  (line) => LyricLine(
                    start: line.start,
                    text: line.text,
                    translation: line.translation,
                  ),
                )
                .toList(),
          ),
        );
      }
    }
  }

  void dispose() {
    parent.removeListener(_sync);
    controller.dispose();
  }
}
