// @dart=3.8

import 'package:flutter/material.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'demo_presets.dart';
import 'studio_localizations.dart';
import 'studio_state.dart';
import 'studio_theme.dart';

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
    final entries = state.catalog;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!horizontal)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
            child: Row(
              children: [
                const Icon(
                  Icons.grid_view_rounded,
                  size: 16,
                  color: studioMuted,
                ),
                const SizedBox(width: 8),
                StudioLabel(
                  '${context.tr('Presets', '预设')} · ${entries.length}',
                ),
              ],
            ),
          ),
        Expanded(
          child: ListView.separated(
            key: PageStorageKey('gallery-$horizontal'),
            scrollDirection: horizontal ? Axis.horizontal : Axis.vertical,
            padding: EdgeInsets.symmetric(
              horizontal: horizontal ? 16 : 4,
              vertical: 2,
            ),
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

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    excludeSemantics: true,
    onTap: onTap,
    label: _label(context),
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
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!compact)
                  Container(
                    height: 68,
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: item.preset.textAlign == TextAlign.center
                        ? Alignment.center
                        : item.preset.textAlign == TextAlign.end
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(9),
                      gradient: LinearGradient(colors: item.background),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment:
                          item.preset.textAlign == TextAlign.center
                          ? CrossAxisAlignment.center
                          : item.preset.textAlign == TextAlign.end
                          ? CrossAxisAlignment.end
                          : CrossAxisAlignment.start,
                      children: [
                        if (item.preset.displayMode ==
                            LyricDisplayMode.scrollable)
                          const Text(
                            'whatever you wanna be',
                            maxLines: 1,
                            overflow: TextOverflow.fade,
                            style: TextStyle(
                              fontSize: 8,
                              color: Colors.white30,
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Text(
                            'Be what you wanna be',
                            maxLines: 1,
                            overflow: TextOverflow.fade,
                            style: TextStyle(
                              fontSize: item.id == 'editorial' ? 13 : 11,
                              color: item.accent,
                              fontWeight: FontWeight.w600,
                              fontFamily: item.id == 'terminal'
                                  ? 'monospace'
                                  : null,
                            ),
                          ),
                        ),
                        if (item.preset.displayMode ==
                            LyricDisplayMode.scrollable)
                          const Text(
                            '成为你想成为的人',
                            maxLines: 1,
                            overflow: TextOverflow.fade,
                            style: TextStyle(
                              fontSize: 7,
                              color: Colors.white30,
                            ),
                          ),
                      ],
                    ),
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
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    item.libraryName == null
                        ? context.tr('Custom preset', '自定义预设')
                        : 'LyricPresets.${item.libraryName}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      color: studioMuted,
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
