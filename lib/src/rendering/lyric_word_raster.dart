import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/painting.dart';
import '../preset/lyric_effects.dart';
import 'lyric_word_layout.dart';

/// A bounded per-view atlas cache. Every glyph has a transparent gutter so
/// bilinear sampling cannot pull coverage from a differently moving neighbor.
class LyricWordRasterCache {
  static const maxEntries = 4;
  static const maxBytes = 32 * 1024 * 1024;
  static const maxDimension = 4096;
  final _entries = LinkedHashMap<LyricWordLine, LyricWordRaster>();
  final _rejected = LinkedHashSet<LyricWordLine>();
  double? _pixelRatio;
  bool _originalColors = false;
  bool _paragraphMask = false;
  int _bytes = 0;
  bool _supported = true;

  bool get supported => _supported;
  int get debugEntryCount => _entries.length;
  int get debugBytes => _bytes;

  LyricWordRaster? get(LyricWordLine line, double pixelRatio,
      {LyricLineTransition? transition,
      bool originalColors = false,
      bool paragraphMask = false}) {
    if (!_supported || !pixelRatio.isFinite || pixelRatio <= 0) return null;
    if (_pixelRatio != pixelRatio ||
        _originalColors != originalColors ||
        _paragraphMask != paragraphMask) {
      clear();
      _pixelRatio = pixelRatio;
      _originalColors = originalColors;
      _paragraphMask = paragraphMask;
    }
    if (_rejected.contains(line)) return null;
    final previous = _entries.remove(line);
    if (previous != null) {
      _entries[line] = previous;
      return previous;
    }
    final slices = <_Slice>[];
    var area = 0;
    var widest = 0;
    void addSlice(Rect bounds, List<Rect> clips) {
      // Integer pixel cells include transparent gutters on all four edges.
      final left = (bounds.left * pixelRatio).floor() - 1;
      final top = (bounds.top * pixelRatio).floor() - 1;
      final right = (bounds.right * pixelRatio).ceil() + 1;
      final bottom = (bounds.bottom * pixelRatio).ceil() + 1;
      final slice = _Slice(
          Rect.fromLTRB(left / pixelRatio, top / pixelRatio, right / pixelRatio,
              bottom / pixelRatio),
          right - left,
          bottom - top,
          clips,
          1 / pixelRatio);
      slices.add(slice);
      area += slice.width * slice.height;
      widest = math.max(widest, slice.width);
    }

    if (paragraphMask) {
      // Project one stable mask for every word, including a moving gradient
      // boundary. Never split ligatures or re-rasterize at the camera scale.
      final pad = (line.style.text.fontSize ?? 14) * line.style.textScale / 2;
      final bounds = (Offset.zero & line.text.size).inflate(pad);
      addSlice(bounds, [bounds]);
    } else {
      for (final character in line.characters) {
        addSlice(character.bounds, character.clips);
      }
    }
    // Per-entry budget guarantees that old/new lines cannot evict each other
    // every frame. Unusually large lines retain the paragraph fallback.
    const entryBytes = maxBytes ~/ maxEntries;
    if (area == 0 || area * 4 > entryBytes || widest > maxDimension) {
      reject(line);
      return null;
    }
    final rowWidth = math.max(widest, math.sqrt(area).ceil());
    var x = 0;
    var y = 0;
    var rowHeight = 0;
    var width = 0;
    // Tall first/last-row clips include overhang. Packing them together avoids
    // reserving their extra height for many short middle-row cells.
    final packed = slices.toList()
      ..sort((a, b) => b.height.compareTo(a.height));
    for (final slice in packed) {
      if (x + slice.width > rowWidth) {
        y += rowHeight;
        x = 0;
        rowHeight = 0;
      }
      slice.source = Rect.fromLTWH(x.toDouble(), y.toDouble(),
          slice.width.toDouble(), slice.height.toDouble());
      x += slice.width;
      width = math.max(width, x);
      rowHeight = math.max(rowHeight, slice.height);
    }
    final height = y + rowHeight;
    final bytes = width * height * 4;
    if (width > maxDimension || height > maxDimension || bytes > entryBytes) {
      reject(line);
      return null;
    }
    while (_entries.length >= maxEntries) {
      final oldest = _entries.remove(_entries.keys.first)!;
      _bytes -= oldest.bytes;
      oldest.dispose();
    }
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (var i = 0; i < slices.length; i++) {
      final character = paragraphMask ? null : line.characters[i];
      if (character != null && character.clips.isEmpty) continue;
      final slice = slices[i];
      canvas.save();
      canvas.translate(slice.source.left, slice.source.top);
      canvas.scale(pixelRatio);
      canvas.translate(-slice.destination.left, -slice.destination.top);
      // The character clip is already inset from the cell by the gutter.
      character?.clip(canvas);
      (originalColors ? line.text : line.mask).paint(canvas, Offset.zero);
      canvas.restore();
    }
    final picture = recorder.endRecording();
    try {
      final image = picture.toImageSync(width, height);
      final remainder = transition != null && transition.state(false).scale < 1
          ? _Remainder.capture(line, pixelRatio, entryBytes - bytes)
          : null;
      final raster = LyricWordRaster(image, slices, bytes, remainder);
      _entries[line] = raster;
      _bytes += raster.bytes;
      return raster;
    } on UnsupportedError {
      _supported = false;
      return null;
    } on Exception {
      reject(line);
      return null;
    } finally {
      picture.dispose();
    }
  }

  void reject(LyricWordLine line) {
    final previous = _entries.remove(line);
    if (previous != null) {
      _bytes -= previous.bytes;
      previous.dispose();
    }
    _rejected.remove(line);
    _rejected.add(line);
    if (_rejected.length > maxEntries) _rejected.remove(_rejected.first);
  }

  void clear() {
    for (final entry in _entries.values) {
      entry.dispose();
    }
    _entries.clear();
    _rejected.clear();
    _bytes = 0;
  }
}

// The even-odd cutout can leave ink outside the individually moving glyphs.
// Keep the extra image separate so its dimensions cannot change the sampling
// coordinates (and thus the antialiasing) of the original atlas.
class _Remainder {
  final ui.Image? image;
  final Rect destination;
  final InlineSpan? span;
  _Remainder(this.image, this.destination, this.span);

  int get bytes => image == null ? 0 : image!.width * image!.height * 4;

  static _Remainder? capture(LyricWordLine line, double ratio, int budget) {
    // Custom paints may depend on the pixels already on the destination.
    final style = line.style.text;
    if (line.source.text.length < 24 ||
        line.source.text.length > 256 ||
        style.foreground != null ||
        style.background != null) {
      return null;
    }
    final recorder = ui.PictureRecorder();
    ui.Picture? picture;
    try {
      // Resolve touching contours before measuring the cutout's actual bounds.
      final bounds =
          Path.combine(PathOperation.union, line.characterCutouts, Path())
              .getBounds();
      if (!bounds.isFinite) return null;
      if (bounds.isEmpty) return _Remainder(null, Rect.zero, line.text.text);
      final left = (bounds.left * ratio).floor() - 1;
      final top = (bounds.top * ratio).floor() - 1;
      final width = (bounds.right * ratio).ceil() + 1 - left;
      final height = (bounds.bottom * ratio).ceil() + 1 - top;
      if (width > LyricWordRasterCache.maxDimension ||
          height > LyricWordRasterCache.maxDimension ||
          width * height * 4 > budget) {
        return null;
      }
      final canvas = Canvas(recorder)
        ..translate(-left.toDouble(), -top.toDouble())
        ..scale(ratio)
        ..clipPath(line.characterCutouts, doAntiAlias: false);
      line.text.paint(canvas, Offset.zero);
      picture = recorder.endRecording();
      final image = picture.toImageSync(width, height);
      return _Remainder(
          image,
          Rect.fromLTWH(
              left / ratio, top / ratio, width / ratio, height / ratio),
          line.text.text);
    } on StateError {
      // Path operations can fail independently of the main atlas.
      return null;
    } on UnsupportedError {
      return null;
    } on Exception {
      return null;
    } finally {
      if (recorder.isRecording) picture = recorder.endRecording();
      picture?.dispose();
    }
  }
}

class LyricWordRaster {
  final ui.Image image;
  final List<_Slice> _slices;
  final int bytes;
  final _Remainder? _remainder;
  final _neutral = Paint()
    ..isAntiAlias = false
    ..filterQuality = FilterQuality.low;
  LyricWordRaster(this.image, this._slices, int atlasBytes, this._remainder)
      : bytes = atlasBytes + (_remainder?.bytes ?? 0);

  bool paintRemainder(Canvas canvas, LyricWordLine line) {
    final extra = _remainder;
    if (extra == null || !identical(extra.span, line.text.text)) return false;
    final remainder = extra.image;
    if (remainder != null) {
      canvas.drawImageRect(
          remainder,
          Rect.fromLTWH(
              0, 0, remainder.width.toDouble(), remainder.height.toDouble()),
          extra.destination,
          _neutral);
    }
    return true;
  }

  void paintMask(Canvas canvas, int ordinal, {Color? tint}) {
    final slice = _slices[ordinal];
    final paint = tint == null
        ? _neutral
        : (Paint()
          ..isAntiAlias = false
          ..filterQuality = FilterQuality.low
          ..colorFilter = ColorFilter.mode(tint, BlendMode.srcIn));
    canvas.drawImageRect(image, slice.source, slice.destination, paint);
  }

  void paintCharacter(Canvas canvas, int ordinal, double lift, Paint? paint) {
    final slice = _slices[ordinal];
    canvas.save();
    try {
      canvas.translate(0, -lift);
      // Match horizontal clipping with adjacent paragraph slices at the final
      // pixel phase, preventing double coverage at mixed highlight boundaries.
      // Keep one physical pixel vertically for the bilinear motion footprint.
      slice.clip(canvas);
      canvas.drawImageRect(
          image, slice.source, slice.destination, paint ?? _neutral);
    } finally {
      canvas.restore();
    }
  }

  void dispose() {
    image.dispose();
    _remainder?.image?.dispose();
  }
}

class _Slice {
  final Rect destination;
  final int width, height;
  late final Rect _rect;
  Path? _path;
  late Rect source;
  _Slice(this.destination, this.width, this.height, List<Rect> clips,
      double gutter) {
    Rect expand(Rect r) =>
        Rect.fromLTRB(r.left, r.top - gutter, r.right, r.bottom + gutter);
    if (clips.length == 1) {
      _rect = expand(clips.first);
    } else {
      final path = Path();
      for (final rect in clips) {
        path.addRect(expand(rect));
      }
      _path = path;
    }
  }

  void clip(Canvas canvas) {
    final path = _path;
    if (path == null) {
      canvas.clipRect(_rect, doAntiAlias: false);
    } else {
      canvas.clipPath(path, doAntiAlias: false);
    }
  }
}
