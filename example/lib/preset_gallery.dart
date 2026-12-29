// @dart=3.8

import 'package:flutter/material.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'demo_presets.dart';
import 'studio_localizations.dart';
import 'studio_state.dart';
import 'studio_theme.dart';
import 'vinyl_record.dart';

class PresetGallery extends StatelessWidget {
  const PresetGallery({
    super.key,
    required this.state,
    this.horizontal = false,
  });
  final StudioState state;
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    final entries = state.filteredCatalog;
    final inset = horizontal ? 16.0 : 4.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!horizontal)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Row(
              children: [
                const Icon(
                  Icons.grid_view_rounded,
                  size: 16,
                  color: studioMuted,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: StudioLabel(
                    '${context.tr('Presets', '预设')} · ${entries.length}',
                  ),
                ),
              ],
            ),
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(inset, 0, inset, 8),
          child: _filters(context),
        ),
        Expanded(
          child: ListView.separated(
            key: PageStorageKey('gallery-$horizontal-${state.filter.name}'),
            scrollDirection: horizontal ? Axis.horizontal : Axis.vertical,
            padding: EdgeInsets.symmetric(horizontal: inset, vertical: 2),
            itemCount: entries.length,
            separatorBuilder: (_, _) => SizedBox(
              width: horizontal ? 10 : 0,
              height: horizontal ? 0 : 10,
            ),
            itemBuilder: (context, index) => _PresetCard(
              item: entries[index],
              compact: horizontal,
              selected: state.selected.id == entries[index].id,
              modified: state.isModified(entries[index]),
              onTap: () => state.select(entries[index]),
            ),
          ),
        ),
      ],
    );
  }

  Widget _filters(BuildContext context) {
    final buttons = [
      for (final filter in PresetFilter.values) _filterButton(context, filter),
    ];
    if (!horizontal) return Wrap(spacing: 2, runSpacing: 4, children: buttons);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Row(children: buttons),
    );
  }

  Widget _filterButton(BuildContext context, PresetFilter filter) {
    final selected = state.filter == filter;
    final label = switch (filter) {
      PresetFilter.all => context.tr('All', '全部'),
      PresetFilter.immersive => context.tr('Immersive', '沉浸'),
      PresetFilter.threeD => '3D',
      PresetFilter.singleLine => context.tr('Single line', '单句'),
      PresetFilter.scrolling => context.tr('Scrolling', '滚动'),
    };
    final button = Semantics(
      selected: selected,
      child: TextButton(
        key: ValueKey('preset-filter-${filter.name}'),
        onPressed: () => state.setFilter(filter),
        style: TextButton.styleFrom(
          foregroundColor: selected ? Colors.white : studioInk,
          backgroundColor: selected ? studioAccent : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          minimumSize: const Size(40, 34),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
    if (!horizontal) return button;
    return Expanded(flex: label.length > 3 ? 2 : 1, child: button);
  }
}

class _PresetCard extends StatelessWidget {
  const _PresetCard({
    required this.item,
    required this.compact,
    required this.selected,
    required this.modified,
    required this.onTap,
  });
  final DemoPreset item;
  final bool compact;
  final bool selected;
  final bool modified;
  final VoidCallback onTap;

  String _label(BuildContext context) {
    final name = item.name.of(context);
    return modified
        ? context.tr('$name preset, modified', '$name预设，已修改')
        : context.tr('$name preset', '$name预设');
  }

  Widget _thumbnail() {
    final preset = item.preset;
    final scrollable = preset.displayMode == LyricDisplayMode.scrollable;
    final active = preset.text.textStyle.merge(preset.text.activeTextStyle);
    return Container(
      height: 68,
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(9),
        gradient: LinearGradient(colors: item.background),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (item.backdrop case final backdrop?) backdrop,
          if (item.isVinyl) const VinylRecord(diameter: 62),
          Padding(
            padding: EdgeInsets.only(left: item.isVinyl ? 48 : 14, right: 14),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: switch (preset.layout.textAlign) {
                TextAlign.center => CrossAxisAlignment.center,
                TextAlign.end => CrossAxisAlignment.end,
                _ => CrossAxisAlignment.start,
              },
              children: [
                if (scrollable)
                  const Text(
                    'The mirror shows a different view',
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    style: TextStyle(fontSize: 8, color: Colors.white30),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text(
                    'Of someone who is strong and true',
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    style: TextStyle(
                      fontSize: item.isMist || item.id == 'editorial' ? 13 : 11,
                      color: item.accent,
                      fontWeight: active.fontWeight,
                      fontFamily: active.fontFamily,
                      fontStyle: active.fontStyle,
                    ),
                  ),
                ),
                if (scrollable)
                  const Text(
                    '那是一个坚强而真实的人',
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    style: TextStyle(fontSize: 7, color: Colors.white30),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    excludeSemantics: true,
    onTap: onTap,
    label: _label(context),
    hint: item.caption?.of(context),
    child: SizedBox(
      width: compact ? 158 : null,
      child: Material(
        color: selected ? Colors.white : const Color(0xFFEEEFE8),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          key: ValueKey('preset-${item.id}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: EdgeInsets.all(compact ? 10 : 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? studioAccent : Colors.transparent,
                width: 1.5,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Only the decorative sample has a fixed height. Keep the
                // accessible preset name and caption at the system scale.
                if (!compact)
                  MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.5,
                    child: _thumbnail(),
                  ),
                Row(
                  children: [
                    if (compact) ...[
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: item.background.first,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 7),
                    ],
                    Expanded(
                      child: Text(
                        item.name.of(context),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    if (modified)
                      const Padding(
                        padding: EdgeInsets.only(right: 4),
                        child: Icon(Icons.circle, size: 5, color: studioAccent),
                      ),
                    Icon(
                      selected
                          ? Icons.check_circle_rounded
                          : Icons.north_east_rounded,
                      size: 15,
                      color: selected ? studioAccent : studioMuted,
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                // Let the caption fit below a scaled title in the phone strip.
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      item.caption?.of(context) ??
                          (item.libraryName == null
                              ? context.tr('Custom preset', '自定义预设')
                              : 'LyricPresets.${item.libraryName}'),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: studioMuted,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
