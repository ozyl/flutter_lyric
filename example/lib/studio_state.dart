// @dart=3.8

import 'package:flutter/foundation.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'demo_presets.dart';

enum PresetFilter {
  all,
  immersive,
  threeD,
  singleLine,
  scrolling;

  // Use the original effects so a card stays put while its draft changes.
  bool matches(DemoPreset item) => switch (this) {
    all => true,
    immersive => item.supportsImmersive(item.preset),
    threeD => !item.preset.edgeTransform.isIdentity,
    singleLine => item.preset.displayMode == LyricDisplayMode.activeLine,
    scrolling => item.preset.displayMode == LyricDisplayMode.scrollable,
  };
}

/// Each gallery entry owns its draft and history for this studio session.
class StudioState extends ChangeNotifier {
  StudioState({List<DemoPreset>? catalog}) : catalog = catalog ?? demoPresets;
  final List<DemoPreset> catalog;
  final Map<String, LyricPreset> _drafts = {};
  final Map<String, List<LyricPreset>> _undo = {};
  final Map<String, List<LyricPreset>> _redo = {};
  int _index = 0;
  LyricPreset? _gestureStart;
  String? _gestureId;
  DemoPreset get selected => catalog[_index];
  LyricPreset get preset => _drafts[selected.id] ?? selected.preset;

  PresetFilter _filter = PresetFilter.all;
  PresetFilter get filter => _filter;
  List<DemoPreset> get filteredCatalog => _filter == PresetFilter.all
      ? catalog
      : catalog.where(_filter.matches).toList(growable: false);

  void setFilter(PresetFilter value) {
    if (_filter == value) return;
    _filter = value;
    notifyListeners();
  }

  // Keep the preview width fixed while a signed slider passes through zero.
  bool get showArtwork {
    final start = _gestureStart ?? preset;
    return start.displayMode == LyricDisplayMode.scrollable &&
        (selected.preset.hasPerspective || start.hasPerspective);
  }

  bool isModified(DemoPreset item) =>
      (_drafts[item.id] ?? item.preset) != item.preset;
  bool get canUndo => _undo[selected.id]?.isNotEmpty ?? false;
  bool get canRedo => _redo[selected.id]?.isNotEmpty ?? false;

  void select(DemoPreset item) {
    endGesture();
    _index = catalog.indexOf(item);
    notifyListeners();
  }

  void beginGesture() {
    _gestureStart = preset;
    _gestureId = selected.id;
  }

  void endGesture() {
    final start = _gestureStart;
    final id = _gestureId;
    _gestureStart = null;
    _gestureId = null;
    if (start != null && id == selected.id && start != preset) {
      _remember(start);
      notifyListeners();
    }
  }

  void _remember(LyricPreset value) {
    final history = _undo.putIfAbsent(selected.id, () => []);
    history.add(value);
    if (history.length > 60) history.removeAt(0);
    _redo[selected.id]?.clear();
  }

  void update(LyricPreset value) {
    if (value == preset) return;
    if (_gestureStart == null) _remember(preset);
    _drafts[selected.id] = value;
    notifyListeners();
  }

  void reset() => update(selected.preset);
  void undo() {
    endGesture();
    if (!canUndo) return;
    _redo.putIfAbsent(selected.id, () => []).add(preset);
    _drafts[selected.id] = _undo[selected.id]!.removeLast();
    notifyListeners();
  }

  void redo() {
    endGesture();
    if (!canRedo) return;
    _undo.putIfAbsent(selected.id, () => []).add(preset);
    _drafts[selected.id] = _redo[selected.id]!.removeLast();
    notifyListeners();
  }
}
