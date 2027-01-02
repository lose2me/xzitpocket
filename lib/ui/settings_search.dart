import 'settings_topics.dart';
import 'kit.dart';
import 'settings_icon.dart';
import 'empty_state.dart';

class SettingsResults extends StatelessWidget {
  const SettingsResults({
    super.key,
    required this.query,
    this.inPane = false,
    required this.androidApi,
    required this.pages,
    required this.onOpen,
  });
  final String query;
  final bool inPane;
  final int androidApi;
  final Map<SettingsSymbol, String> pages;
  final void Function(SettingsSymbol page, SettingTopic? match) onOpen;

  @override
  Widget build(BuildContext context) {
    final term = query.trim().toLowerCase();
    if (term.isEmpty) return const SizedBox.shrink();
    final model = context.model;
    final prefs = model.prefs;
    final locale = Strings.of(context);
    final results = <Widget>[], secondary = <Widget>[];
    bool matches(String text) =>
        text.toLowerCase().contains(term) ||
        locale != 0 &&
            Strings.translate(locale, text).toLowerCase().contains(term);
    for (final MapEntry(key: page, value: title) in pages.entries) {
      final direct = <SettingTopic?>[], related = <SettingTopic?>[];
      if (matches(title)) {
        direct.add(null);
      } else if (page == SettingsSymbol.reminders && matches('课前提醒、次日课程提醒')) {
        related.add(null);
      }
      for (final item in SettingTopic.forPage(
        page,
        androidApi: androidApi,
        weather: prefs.flag('weather', true),
        aiProvider: prefs.str('aiProvider', 'free'),
        superIsland: model.reminderSettings.flag('superIsland'),
        store: page == SettingsSymbol.update && model.updates.store,
      )) {
        if (matches(item.title)) {
          direct.add(item);
        } else if (item.keywords.any(matches)) {
          related.add(item);
        }
      }
      if (direct.isEmpty && related.isEmpty) continue;
      // Groups with a title match come before description-only matches.
      final group = direct.isEmpty ? secondary : results;
      group.add(
        NexioCard(
          children: [
            for (final (i, item) in [...direct, ...related].indexed)
              _Hit(
                icon: i == 0 ? page : null,
                title: context.tr(item?.title ?? title),
                path: [
                  context.tr(title),
                  if (item != null && item.section.isNotEmpty)
                    context.tr(item.section),
                  context.tr(item?.title ?? title),
                ].join('/'),
                term: term,
                open: () => item?.target == SettingsTarget.appearance
                    ? onOpen(SettingsSymbol.reminders, SettingTopic.appearance)
                    : onOpen(page, item),
              ),
          ],
        ),
      );
      group.add(gap);
    }
    results.addAll(secondary);
    // On tablets the search results use the full page's top spacing
    // even when the category list is embedded beside its detail pane.
    final inset = inPane ? 16.0 : 4.0;
    if (results.isNotEmpty) {
      return Padding(
        padding: EdgeInsets.only(top: inset),
        child: Column(mainAxisSize: MainAxisSize.min, children: results),
      );
    }
    // Anchor the illustration to the window, independent of keyboard height.
    // A minimum rather than a fixed height lets large text grow and scroll.
    final top =
        MediaQuery.paddingOf(context).top +
        PageShell.toolbarHeight +
        SettingsSearchHeader.paddingOf(context, inPane).vertical +
        NexioSearch.heightOf(context) +
        inset;
    final offset = MediaQuery.sizeOf(context).height * .46 - top;
    return Padding(
      padding: EdgeInsets.only(top: inset),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: offset > 0 ? 2 * offset : 0),
        child: const Center(
          child: PageEmptyState(NexioSymbol.search, '未找到相关设置', '试试更短的关键词'),
        ),
      ),
    );
  }
}

class _Hit extends StatelessWidget {
  const _Hit({
    required this.icon,
    required this.title,
    required this.path,
    required this.term,
    required this.open,
  });
  final SettingsSymbol? icon;
  final String title, path, term;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    final accent = TextStyle(color: context.accent);
    final spans = <TextSpan>[];
    var start = 0;
    for (final match in term.allMatches(title.toLowerCase())) {
      spans.add(TextSpan(text: title.substring(start, match.start)));
      spans.add(
        TextSpan(text: title.substring(match.start, match.end), style: accent),
      );
      start = match.end;
    }
    spans.add(TextSpan(text: title.substring(start)));
    return NexioPress(
      onTap: open,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            if (icon != null) ...[
              SettingsIcon(icon!),
              const SizedBox(width: 16),
            ] else
              const SizedBox(width: 44),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(children: spans),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      height: 1.44,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    path,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.42,
                      color: context.ink.withValues(alpha: .6),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Remains below the collapsed app bar while the matches scroll underneath.
class SettingsSearchHeader extends StatelessWidget {
  const SettingsSearchHeader({
    super.key,
    required this.expanded,
    required this.inPane,
    required this.controller,
    required this.focus,
    required this.onChanged,
    required this.onCancel,
  });

  final bool inPane;
  static EdgeInsets paddingOf(BuildContext context, bool inPane) =>
      PageShell.tabletLayout(context)
      ? EdgeInsets.fromLTRB(20, 8, 20, inPane ? 18 : 30)
      : const EdgeInsets.fromLTRB(16, 8, 16, 18);
  final bool expanded;
  final TextEditingController controller;
  final FocusNode focus;
  final ValueChanged<String> onChanged;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final material = context.glass;
    final solid = material == GlassMaterial.solid;
    final surface = context.dark
        ? const Color(0xff242424)
        : const Color(0xfffafafa);
    final fill = solid
        ? surface
        : Theme.of(context).colorScheme.surfaceContainerHigh;
    final progress = NexioTopBarMaterial.progressOf(context);
    final height = NexioSearch.heightOf(context);
    final field = NexioSearch(
      key: const ValueKey('settings-search'),
      hint: expanded ? '' : context.tr('搜索设置项'),
      fillColor: Colors.transparent,
      controller: controller,
      focusNode: focus,
      onChanged: onChanged,
      onSubmitted: (_) => focus.unfocus(),
      clearLabel: context.tr('清除搜索内容'),
      onClear: controller.text.isNotEmpty
          ? () {
              controller.clear();
              onChanged('');
              focus.requestFocus();
            }
          : null,
    );
    Widget surfaceLayer(BuildContext context, Widget? child) {
      final alpha = solid ? 0.0 : progress.value;
      return GlassBud.trailing(
        visible: expanded,
        size: Size.square(height),
        spacing: const EdgeInsetsDirectional.only(start: 10, end: 2),
        material: alpha == 0 ? GlassMaterial.solid : material,
        control: GlassControl.button,
        baseTint: alpha == 0 ? fill : null,
        panel: Stack(
          alignment: Alignment.center,
          children: [
            if (alpha > 0)
              Positioned.fill(
                child: FadeTransition(
                  opacity: progress,
                  child: SoftGlass(
                    radius: height / 2,
                    material: material,
                    control: GlassControl.bar,
                    tint: material.refracts
                        ? null
                        : surface.withValues(alpha: context.dark ? .84 : .76),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(),
                  color: fill.withValues(alpha: 1 - alpha),
                ),
              ),
            ),
            child!,
          ],
        ),
        child: Tooltip(
          message: context.tr('取消'),
          child: NexioPress(
            onTap: onCancel,
            child: Center(
              child: NexioIcon(
                NexioSymbol.close,
                size: 23,
                color: context.ink.withValues(alpha: .6),
              ),
            ),
          ),
        ),
      );
    }

    return PinnedHeaderSliver(
      child: Padding(
        padding: paddingOf(context, inPane),
        child: AnimatedBuilder(
          animation: progress,
          builder: surfaceLayer,
          child: SizedBox(height: height, child: field),
        ),
      ),
    );
  }
}
