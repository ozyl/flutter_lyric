// @dart=3.8

import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

const studioLocales = [Locale('en'), Locale('zh')];
const studioDelegates = GlobalMaterialLocalizations.delegates;

// Studio has one translation per language. A later exact match must not
// outrank an earlier regional variant such as zh-CN.
Locale resolveStudioLocale(
  List<Locale>? preferred,
  Iterable<Locale> supported,
) {
  for (final locale in preferred ?? const <Locale>[]) {
    for (final candidate in supported) {
      if (candidate.languageCode == locale.languageCode) return candidate;
    }
  }
  return supported.first;
}

enum StudioLanguage {
  system(null),
  chinese(Locale('zh')),
  english(Locale('en'));

  const StudioLanguage(this.locale);
  final Locale? locale;

  static const _key = 'flutter_lyric.studio.language';

  static Future<StudioLanguage> load() async {
    try {
      final code = await SharedPreferencesAsync().getString(_key);
      return values.firstWhere(
        (language) => language.locale?.languageCode == code,
        orElse: () => system,
      );
    } catch (_) {
      // A blocked browser storage API must not prevent the demo from starting.
      return system;
    }
  }

  Future<void> save() async {
    try {
      final preferences = SharedPreferencesAsync();
      final code = locale?.languageCode;
      if (code == null) {
        await preferences.remove(_key);
      } else {
        await preferences.setString(_key, code);
      }
    } catch (_) {
      // Keep the selection for this session even if storage is unavailable.
    }
  }
}

extension StudioLocalizations on BuildContext {
  bool get isChinese => Localizations.localeOf(this).languageCode == 'zh';

  String tr(String en, String zh) => isChinese ? zh : en;
}

/// Bilingual metadata stored with a preset, control or pending error.
/// Resolve it at build time so existing state follows language changes.
class StudioText {
  const StudioText(this.en, this.zh);
  final String en;
  final String zh;

  String of(BuildContext context) => context.tr(en, zh);
}
