import 'reminder_access.dart';
import 'kit.dart';
import 'settings_icon.dart';
import 'empty_state.dart';

/// The same destination may appear twice, for example the AI import action
/// under AI features and under import/export. Keep its path with the result.
class SettingTopic {
  const SettingTopic(this.title, [this.section = '', this.aliases = ''])
    : export = false;
  const SettingTopic.output(this.title, this.section, [this.aliases = ''])
    : export = true;
  final String title, section, aliases;
  final bool export;

  static List<SettingTopic> forPage(
    SettingsSymbol page, {
    required int androidApi,
    required bool weather,
    String aiProvider = 'free',
    bool superIsland = false,
  }) => switch (page) {
    SettingsSymbol.schedule => const [
      SettingTopic('开始上课日期', '', '开学日期 学期'),
      SettingTopic('当前周数'),
      SettingTopic('本学期总周数'),
      SettingTopic('课表节数'),
      SettingTopic('上课时间', '', '作息时间'),
      SettingTopic('节假日与调休', '', '补课 假期'),
      SettingTopic('智能显示周末'),
      SettingTopic('显示非本周课程'),
      SettingTopic('排班模式', '其他'),
      SettingTopic('开启新学期', '其他'),
    ],
    SettingsSymbol.reminders => [
      const SettingTopic('开启提醒'),
      const SettingTopic('下节课提醒', '提醒内容', '提前提醒时间'),
      const SettingTopic('次日课程提醒', '提醒内容'),
      const SettingTopic('课中提醒', '提醒内容', '提醒时机 倒计时 全程 距下课'),
      const SettingTopic('通知外观', '', '通知样式 通知精简 精简范围'),
      const SettingTopic('显示教师', '下课与课间'),
      if (ReminderAccess.dnd.available(androidApi))
        const SettingTopic('自动开启勿扰', '上课勿扰', '勿扰模式档位 静音模式 完全勿扰 优先通知'),
      const SettingTopic('连堂课分节倒计时', '下课与课间'),
      const SettingTopic('下课提醒', '下课与课间'),
      for (final permission in ReminderAccess.forApi(androidApi))
        SettingTopic(
          permission.title,
          '系统权限',
          permission == ReminderAccess.precise ? '精准闹钟' : '',
        ),
    ],
    SettingsSymbol.widgets => [
      const SettingTopic('自定义', '', '小部件壁纸'),
      if (androidApi > 0) ...[
        const SettingTopic('小组件适应布局'),
        const SettingTopic('直接添加', '其他操作'),
      ],
      const SettingTopic('隐藏已结束课程', '显示内容', '今日课程 今明课程'),
      const SettingTopic('显示教师', '显示内容'),
      const SettingTopic('显示日程', '显示内容'),
      const SettingTopic('深色模式', '外观'),
      const SettingTopic('字体大小', '外观'),
      const SettingTopic('背景不透明度', '外观'),
    ],
    SettingsSymbol.assistant => [
      const SettingTopic('免费额度'),
      const SettingTopic('服务商', '模型服务商', '模型服务商'),
      if (aiProvider == 'custom') const SettingTopic('接口地址', '模型服务商', '服务地址'),
      if (aiProvider != 'free') ...const [
        SettingTopic('模型名', '模型服务商', '模型名称'),
        SettingTopic('API key', '模型服务商', '密钥'),
        SettingTopic('测试', '模型服务商', '测试连接'),
      ],
      const SettingTopic('AI 文本导入', '功能入口'),
      const SettingTopic('通知精简缩略语', '功能入口', 'AI 简称'),
      const SettingTopic('MCP 服务', '', 'AI'),
    ],
    SettingsSymbol.personalization => [
      const SettingTopic('浅色模式', '', '主题'),
      const SettingTopic('深色模式', '', '主题'),
      const SettingTopic('自动切换深色模式', '', '主题'),
      if (androidApi >= 31) const SettingTopic('莫奈取色', '', '壁纸'),
      const SettingTopic('应用材质效果', '', '液态玻璃'),
      const SettingTopic('渐进模糊样式', '', 'COUI'),
      if (androidApi > 0 && superIsland)
        const SettingTopic('小米超级岛光效', '', '流动光效'),
      const SettingTopic('主界面风格', '应用设置', '沉浸模式'),
      const SettingTopic('默认首页', '应用设置'),
      if (androidApi >= 34) const SettingTopic('预测性返回动画', '应用设置'),
      const SettingTopic('显示天气', '应用设置'),
      const SettingTopic('应用触感反馈', '应用设置', '振动 震动'),
      if (androidApi > 0) const SettingTopic('隐藏后台', '应用设置', '最近任务'),
      const SettingTopic('天气数据源', '数据源', '天气预报'),
      if (weather) const SettingTopic('天气', '数据源'),
      const SettingTopic('节假日数据源', '数据源', '假期 调休'),
    ],
    SettingsSymbol.transfer => [
      const SettingTopic('AI 文本导入', '导入方式'),
      const SettingTopic('CalDAV 导入', '导入方式', '连接 CalDAV 服务器导入或定时同步'),
      const SettingTopic('分享口令导入', '口令'),
      const SettingTopic('WakeUp 课表文件导入', '文件'),
      const SettingTopic('星链课表分享码导入', '口令'),
      const SettingTopic('JSON 文件导入', '文件'),
      const SettingTopic('ICS 文件导入', '文件'),
      const SettingTopic('粘贴课表数据', '其他操作'),
      const SettingTopic.output('选择课表', '导出课表'),
      const SettingTopic.output('JSON 格式导出', '导出格式', '导出 JSON'),
      const SettingTopic.output('ICS 格式导出', '导出格式', '导出 ICS'),
      const SettingTopic.output('口令分享导出', '导出课表', '生成分享口令 分享课表'),
      const SettingTopic.output('同步到日历', '导出课表', '系统日历'),
      const SettingTopic.output('同步日程与考试', '其他操作', '系统日历'),
      if (androidApi > 0) ...[
        const SettingTopic.output('导出到手环', '导出课表', '小米运动健康 打包JSON并推送到手表/手环'),
        const SettingTopic.output('导出到安卓手表', '导出课表', '发送到手表 蓝牙'),
      ],
      const SettingTopic.output('复制课表数据', '其他操作'),
      const SettingTopic.output('日历提醒', '其他操作'),
      const SettingTopic.output('导出文本', '其他操作'),
    ],
    SettingsSymbol.backup => const [
      SettingTopic('备份到', '备份'),
      SettingTopic('备份模式', '备份'),
      SettingTopic('选择课表', '备份'),
      SettingTopic('WebDAV 云同步', '其他操作', '云端'),
      SettingTopic('从文件恢复', '其他操作'),
    ],
    SettingsSymbol.feedback => const [
      SettingTopic('加入交流群', '联系我们', 'QQ'),
      SettingTopic('加入频道', '联系我们', 'QQ'),
      SettingTopic('前往GitHub反馈', '反馈与建议', 'Issues'),
      SettingTopic('应用内反馈', '反馈与建议', 'Bug 反馈 功能建议 我的反馈'),
      SettingTopic('查看开发进度', '开发进度', '开发进度 Bug 修复 新功能'),
    ],
    SettingsSymbol.update => const [
      SettingTopic('更新设置'),
      SettingTopic('更新通道', '更新设置', '稳定版 Beta'),
      SettingTopic('下载源', '更新设置', 'GitHub Gitee'),
      SettingTopic('自动检查更新', '更新设置', '自动更新'),
      SettingTopic('更新提醒', '更新设置'),
    ],
    SettingsSymbol.support => const [],
    SettingsSymbol.about => const [
      SettingTopic('应用语言', '', '设置语言 跟随系统'),
      SettingTopic('项目仓库', '', 'GitHub Gitee'),
      SettingTopic('更新日志'),
      SettingTopic('开源协议', '', '第三方开源许可 AGPL'),
      SettingTopic('隐私政策', '', '撤回同意'),
      SettingTopic('特别致谢'),
      SettingTopic('功能日志录制', '', '分享 诊断 崩溃'),
    ],
  };
}

class SettingsResults extends StatelessWidget {
  const SettingsResults({
    super.key,
    required this.query,
    required this.androidApi,
    required this.pages,
    required this.onOpen,
  });
  final String query;
  final int androidApi;
  final Map<SettingsSymbol, String> pages;
  final void Function(SettingsSymbol page, SettingTopic? match) onOpen;

  @override
  Widget build(BuildContext context) {
    final term = query.trim().toLowerCase();
    if (term.isEmpty) return const SizedBox.shrink();
    final weather = context.model.prefs.flag('weather', true);
    final results = <Widget>[];
    bool matches(String s) =>
        s.toLowerCase().contains(term) ||
        context.tr(s).toLowerCase().contains(term);
    for (final page in pages.keys) {
      final title = pages[page]!;
      final direct = <SettingTopic?>[], related = <SettingTopic>[];
      if (matches(title)) direct.add(null);
      for (final item in SettingTopic.forPage(
        page,
        androidApi: androidApi,
        weather: weather,
        aiProvider: context.model.prefs.str('aiProvider', 'free'),
        superIsland: context.model.reminderSettings.flag('superIsland'),
      )) {
        if (matches(item.title)) {
          direct.add(item);
        } else if (item.aliases.isNotEmpty &&
            item.aliases.split(' ').any(matches)) {
          related.add(item);
        }
      }
      if (direct.isEmpty && related.isEmpty) continue;
      results.add(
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
                open: () {
                  if (item?.title == '通知精简缩略语') {
                    onOpen(
                      SettingsSymbol.reminders,
                      const SettingTopic('通知外观', '', '通知样式 通知精简 精简范围'),
                    );
                  } else {
                    onOpen(page, item);
                  }
                },
              ),
          ],
        ),
      );
      results.add(gap);
    }
    const inset = 4.0;
    if (results.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: inset),
        child: Column(mainAxisSize: MainAxisSize.min, children: results),
      );
    }
    // Anchor the illustration to the window, independent of keyboard height.
    // A minimum rather than a fixed height lets large text grow and scroll.
    final top =
        MediaQuery.paddingOf(context).top +
        PageShell.toolbarHeight +
        SettingsSearchHeader.paddingOf(context).vertical +
        NexioSearch.heightOf(context) +
        inset;
    final offset = MediaQuery.sizeOf(context).height * .46 - top;
    return Padding(
      padding: const EdgeInsets.only(top: inset),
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
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 9),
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
                      height: 1.35,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    path,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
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
    required this.controller,
    required this.focus,
    required this.onChanged,
    required this.onCancel,
  });

  static EdgeInsets paddingOf(BuildContext context) =>
      PageShell.tabletLayout(context)
      ? const EdgeInsets.fromLTRB(20, 8, 20, 30)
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
        padding: paddingOf(context),
        child: AnimatedBuilder(
          animation: progress,
          builder: surfaceLayer,
          child: SizedBox(height: height, child: field),
        ),
      ),
    );
  }
}
