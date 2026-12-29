import 'package:flutter/painting.dart';

// Flutter 3.10 uses 8-bit color channels. On newer SDKs the native Color
// members take precedence over these extensions and preserve float precision.
extension ColorCompatibility on Color {
  // ignore: deprecated_member_use
  double get a => alpha / 255;

  // ignore: deprecated_member_use
  Color withValues({required double alpha}) => withOpacity(alpha);
}

Color colorWithOpacity(Color color, double alpha) =>
    color.withValues(alpha: alpha);
double colorOpacity(Color color) => color.a;

// Flutter 3.10 lacks Paint.from. Never mutate the preset's Paint because
// it can be shared by several lines and by both ends of a transition.
Paint recolorForeground(Paint source, Color color) => Paint()
  ..color = color
  ..style = source.style
  ..strokeWidth = source.strokeWidth
  ..strokeCap = source.strokeCap
  ..strokeJoin = source.strokeJoin
  ..strokeMiterLimit = source.strokeMiterLimit
  ..isAntiAlias = source.isAntiAlias
  ..blendMode = source.blendMode
  ..shader = source.shader
  ..maskFilter = source.maskFilter
  ..colorFilter = source.colorFilter
  ..imageFilter = source.imageFilter
  ..filterQuality = source.filterQuality
  ..invertColors = source.invertColors;
