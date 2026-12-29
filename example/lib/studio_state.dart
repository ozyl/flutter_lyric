// @dart=3.8

import 'package:flutter/foundation.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'demo_line_transitions.dart';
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

// A timing edit can equal the other mode's default. Keep the paired
// transition with the draft so undo and redo preserve that distinction.
typedef _Draft = ({LyricPreset preset, LyricLineTransition? otherMode});

LyricLineTransition _applyTimingEdits(
  LyricLineTransition target,
  LyricLineTransition before,
  LyricLineTransition after,
) {
  T? changed<T>(T old, T next) => next == old ? null : next;
  return target.copyWith(
    enterDuration: changed(before.enterDuration, after.enterDuration),
    exitDuration: changed(before.exitDuration, after.exitDuration),
    enterCurve: changed(before.enterCurve, after.enterCurve),
    exitCurve: changed(before.exitCurve, after.exitCurve),
  );
}

/// Each gallery entry owns its draft and history for this studio session.
class StudioState extends ChangeNotifier {
  StudioState({List<DemoPreset>? catalog}) : catalog = catalog ?? demoPresets;
  final List<DemoPreset> catalog;
  final Map<String, _Draft> _drafts = {};
  final Map<String, List<_Draft>> _undo = {};
  final Map<String, List<_Draft>> _redo = {};
  int _index = 0;
  _Draft? _gestureStart;
  String? _gestureId;
  DemoPreset get selected => catalog[_index];
  _Draft get _draft =>
      _drafts[selected.id] ?? (preset: selected.preset, otherMode: null);
  LyricPreset get preset => _draft.preset;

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
    final start = _gestureStart?.preset ?? preset;
    return start.displayMode == LyricDisplayMode.scrollable &&
        (selected.preset.hasPerspective || start.hasPerspective);
  }

  bool isModified(DemoPreset item) {
    final draft = _drafts[item.id];
    return draft != null &&
        (draft.preset != item.preset || draft.otherMode != null);
  }

  bool get canUndo => _undo[selected.id]?.isNotEmpty ?? false;
  bool get canRedo => _redo[selected.id]?.isNotEmpty ?? false;

  void select(DemoPreset item) {
    endGesture();
    _index = catalog.indexOf(item);
    notifyListeners();
  }

  void beginGesture() {
    _gestureStart = _draft;
    _gestureId = selected.id;
  }

  void endGesture() {
    final start = _gestureStart;
    final id = _gestureId;
    _gestureStart = null;
    _gestureId = null;
    if (start != null && id == selected.id && start != _draft) {
      _remember(start);
      notifyListeners();
    }
  }

  void _remember(_Draft value) {
    final history = _undo.putIfAbsent(selected.id, () => []);
    history.add(value);
    if (history.length > 60) history.removeAt(0);
    _redo[selected.id]?.clear();
  }

  DemoLineTransition? get selectedTransition {
    final current = preset.lineTransition;
    return demoLineTransitions.where((item) {
      final candidate = item.forMode(preset.displayMode);
      return candidate.enabled == current.enabled &&
          candidate.legacyScale == current.legacyScale &&
          candidate.resolver == current.resolver &&
          candidate.maxDisplacement == current.maxDisplacement &&
          candidate.maxBlurSigma == current.maxBlurSigma &&
          candidate.maxScale == current.maxScale &&
          listEquals(candidate.effects, current.effects);
    }).firstOrNull;
  }

  void setDisplayMode(LyricDisplayMode mode) {
    if (mode == preset.displayMode) return;
    final item = selectedTransition;
    if (item == null || item.singleLine == null) {
      update(preset.copyWith(displayMode: mode));
      return;
    }

    final current = preset.lineTransition;
    final from = item.forMode(preset.displayMode);
    final to = item.forMode(mode);
    final next = _draft.otherMode ?? _applyTimingEdits(to, from, current);
    // Keep a snapshot only when the reverse mapping would lose an edit.
    final restored = _applyTimingEdits(from, to, next);
    _save((
      preset: preset.copyWith(displayMode: mode, lineTransition: next),
      otherMode: restored == current ? null : current,
    ));
  }

  void update(LyricPreset value) {
    if (value == preset) return;
    final before = preset.lineTransition;
    final after = value.lineTransition;
    var other = _draft.otherMode;
    if (value.displayMode != preset.displayMode ||
        before.resolver != after.resolver) {
      other = null;
    } else if (other != null && before != after) {
      other = _applyTimingEdits(other, before, after);
    }
    _save((preset: value, otherMode: other));
  }

  void _save(_Draft value) {
    if (value == _draft) return;
    if (_gestureStart == null) _remember(_draft);
    _drafts[selected.id] = value;
    notifyListeners();
  }

  void reset() => _save((preset: selected.preset, otherMode: null));

  void undo() {
    endGesture();
    if (!canUndo) return;
    _redo.putIfAbsent(selected.id, () => []).add(_draft);
    _drafts[selected.id] = _undo[selected.id]!.removeLast();
    notifyListeners();
  }

  void redo() {
    endGesture();
    if (!canRedo) return;
    _undo.putIfAbsent(selected.id, () => []).add(_draft);
    _drafts[selected.id] = _redo[selected.id]!.removeLast();
    notifyListeners();
  }
}
