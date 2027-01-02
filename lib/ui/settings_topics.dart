import 'reminder_access.dart';
import 'settings_icon.dart';

enum SettingsTarget {
  page,
  export,
  appearance,
  routines,
  holidays,
  aiImport,
  mcp,
  webDav,
  updatePreferences,
  history,
  license,
  privacy,
  feedback,
  roadmap,
  feedbackHistory,
}

/// A result retains its breadcrumb even when the same label appears in another
/// group. Only controls on the destination page need to scroll into view.
class SettingTopic {
  const SettingTopic(this.title, [this.section = '', this.keywords = const []])
    : target = SettingsTarget.page;
  const SettingTopic.output(
    this.title,
    this.section, [
    this.keywords = const [],
  ]) : target = SettingsTarget.export;
  const SettingTopic.link(
    this.target,
    this.title, [
    this.section = '',
    this.keywords = const [],
  ]);

  final String title, section;
  final List<String> keywords;
  final SettingsTarget target;

  String? get focus => switch (target) {
    SettingsTarget.page || SettingsTarget.export => title,
    SettingsTarget.updatePreferences when section.isNotEmpty => title,
    _ => null,
  };

  static const feedback = SettingTopic.link(
    SettingsTarget.feedback,
    '应用内反馈',
    '反馈与建议',
    ['在应用内提交 Bug 报告或功能建议', 'Bug', '反馈', '功能建议'],
  );
  static const appearance = SettingTopic('通知外观', '', ['通知样式', '精简范围']);

  static List<SettingTopic> forPage(
    SettingsSymbol page, {
    required int androidApi,
    required bool weather,
    String aiProvider = 'free',
    bool superIsland = false,
    bool store = false,
  }) => switch (page) {
    SettingsSymbol.schedule => const [
      SettingTopic('开始上课日期', '', ['开学日期', '学期']),
      SettingTopic('当前周数'),
      SettingTopic('本学期总周数'),
      SettingTopic('课表节数'),
      SettingTopic.link(SettingsTarget.routines, '上课时间', '', [
        '管理课表的节数与课程时间',
        '作息时间',
      ]),
      SettingTopic.link(SettingsTarget.holidays, '节假日与调休', '', ['补课', '假期']),
      SettingTopic('智能显示周末', '', ['开启后隐藏无课的周六日']),
      SettingTopic('显示非本周课程'),
      SettingTopic('排班模式', '', ['同时对比多个课表的排班情况']),
      SettingTopic('开启新学期', '', ['复用当前课表设置，创建空课程的新课表']),
    ],
    SettingsSymbol.reminders => [
      const SettingTopic('开启提醒'),
      const SettingTopic('下节课提醒', '', [
        '提供下节上课时间、地点等信息，和上课勿扰等操作建议',
        '下节课提醒设置',
        '提前提醒时间',
      ]),
      const SettingTopic('次日课程提醒', '', ['提供明天课程、首节时间、地点等信息，和定闹钟等操作建议', '提醒时间']),
      const SettingTopic('课中提醒', '', [
        '上课中展示距离下课时间与课程状态',
        '提醒时机',
        '倒计时',
        '全程',
        '距下课',
      ]),
      appearance,
      const SettingTopic.link(SettingsTarget.appearance, '通知精简'),
      const SettingTopic.link(SettingsTarget.appearance, '精简方式'),
      const SettingTopic.link(SettingsTarget.appearance, '查看精简预览', '', [
        '预览精简后的课程地点',
      ]),
      const SettingTopic('显示教师', '下课与课间'),
      if (ReminderAccess.dnd.available(androidApi))
        const SettingTopic('自动开启勿扰', '', [
          '上课时自动勿扰，下课后恢复',
          '勿扰模式档位',
          '静音模式',
          '完全勿扰',
          '优先通知',
        ]),
      const SettingTopic('连堂课分节倒计时', '下课与课间'),
      const SettingTopic('下课提醒', '下课与课间'),
      for (final permission in ReminderAccess.forApi(androidApi))
        SettingTopic(
          permission.title,
          '',
          permission == ReminderAccess.precise ? const ['精准闹钟'] : const [],
        ),
    ],
    SettingsSymbol.widgets => [
      const SettingTopic('自定义', '', ['小部件壁纸']),
      if (androidApi > 0) ...[
        const SettingTopic('小组件适应布局'),
        const SettingTopic('直接添加', '其他操作'),
      ],
      const SettingTopic('隐藏已结束课程', '显示内容', ['今日课程', '今明课程']),
      const SettingTopic('显示教师', '显示内容'),
      const SettingTopic('显示日程', '显示内容'),
      const SettingTopic('深色模式', '外观'),
      const SettingTopic('字体大小', '外观'),
      const SettingTopic('背景不透明度', '外观'),
    ],
    SettingsSymbol.assistant => [
      const SettingTopic('免费额度'),
      const SettingTopic('服务商', '模型服务商', ['模型服务商']),
      if (aiProvider == 'custom') const SettingTopic('接口地址', '模型服务商', ['服务地址']),
      if (aiProvider != 'free') ...const [
        SettingTopic('模型名', '模型服务商', ['模型名称']),
        SettingTopic('API key', '模型服务商', ['密钥']),
        SettingTopic('测试', '模型服务商', ['测试连接']),
      ],
      const SettingTopic.link(SettingsTarget.aiImport, 'AI 文本导入', '功能入口', [
        '用提示词把课表文本整理成导入格式',
      ]),
      const SettingTopic.link(SettingsTarget.appearance, '通知精简缩略语', '功能入口', [
        'AI 自动压缩课程名与上课地点',
        'AI',
        '简称',
      ]),
      const SettingTopic.link(SettingsTarget.mcp, 'MCP 服务', '', [
        '让 AI 助手直接查询或修改Nexio课程表',
        'AI',
      ]),
    ],
    SettingsSymbol.personalization => [
      const SettingTopic('浅色模式', '', ['主题']),
      const SettingTopic('深色模式', '', ['主题']),
      const SettingTopic('自动切换深色模式', '', ['主题']),
      if (androidApi >= 31)
        const SettingTopic('莫奈取色', '', ['跟随系统壁纸对应用进行配色', '壁纸']),
      const SettingTopic('应用材质效果', '', ['液态玻璃']),
      const SettingTopic('渐进模糊样式', '', ['COUI']),
      if (androidApi > 0 && superIsland)
        const SettingTopic('小米超级岛光效', '', ['在小米超级岛展开态显示流动光效', '流动光效']),
      const SettingTopic('主界面风格', '应用设置', ['沉浸模式隐藏底部导航', '沉浸模式']),
      const SettingTopic('默认首页', '应用设置', ['首次启动时默认显示的页面']),
      if (androidApi >= 34)
        const SettingTopic('预测性返回动画', '应用设置', ['返回进度实时跟随手指的动画']),
      const SettingTopic('显示天气', '应用设置', ['今日页与课表顶栏的天气显示']),
      const SettingTopic('应用触感反馈', '应用设置', ['点击、滑动、底栏切换等操作的震动反馈', '振动', '震动']),
      if (androidApi > 0)
        const SettingTopic('隐藏后台', '应用设置', ['返回桌面时，隐藏应用的最近任务卡片', '最近任务']),
      const SettingTopic('天气数据源', '数据源', ['天气预报']),
      if (weather) const SettingTopic('天气', '数据源'),
      const SettingTopic('节假日数据源', '数据源', ['假期与调休安排的获取来源', '假期', '调休']),
    ],
    SettingsSymbol.transfer => [
      const SettingTopic('AI 文本导入', '导入方式', ['粘贴由AI解析后的课程进行导入']),
      const SettingTopic('CalDAV 导入', '导入方式', ['连接 CalDAV 服务器导入或定时同步']),
      const SettingTopic('分享口令导入', '口令', ['输入好友分享的口令导入课表']),
      const SettingTopic('WakeUp 课表文件导入', '文件'),
      const SettingTopic('星链课表分享码导入', '口令', ['输入星链课表分享码即可获取']),
      const SettingTopic('JSON 文件导入', '文件', ['支持拾光课程表/Nexio课程表']),
      const SettingTopic('ICS 文件导入', '文件', ['从日程文件导入课程']),
      const SettingTopic('粘贴课表数据', '其他操作'),
      const SettingTopic.output('选择课表', '导出课表'),
      const SettingTopic.output('JSON 格式导出', '导出格式', [
        '导出课表为JSON格式',
        '导出',
        'JSON',
      ]),
      const SettingTopic.output('ICS 格式导出', '导出格式', ['导出课表为日程格式', '导出', 'ICS']),
      const SettingTopic.output('口令分享导出', '导出课表', [
        '生成趣味口令与分享图片',
        '生成分享口令',
        '分享课表',
      ]),
      const SettingTopic.output('同步到日历', '导出课表', ['把课表逐节课写进系统日历', '系统日历']),
      const SettingTopic.output('同步日程与考试', '其他操作', ['系统日历']),
      if (androidApi > 0) ...[
        const SettingTopic.output('导出到手环', '导出课表', [
          '打包JSON并推送到手表/手环',
          '小米运动健康',
        ]),
        const SettingTopic.output('导出到安卓手表', '导出课表', [
          '通过蓝牙把课表发送到安卓手表',
          '发送到手表',
          '蓝牙',
        ]),
      ],
      const SettingTopic.output('复制课表数据', '其他操作'),
      const SettingTopic.output('日历提醒', '其他操作'),
      const SettingTopic.output('导出文本', '其他操作'),
    ],
    SettingsSymbol.backup => const [
      SettingTopic('备份到', '备份'),
      SettingTopic('备份模式', '备份'),
      SettingTopic('选择课表', '备份'),
      SettingTopic.link(SettingsTarget.webDav, 'WebDAV 云同步', '备份', [
        '配置服务器地址与应用密码',
        '云端',
      ]),
      SettingTopic('备份文件夹', '其他操作'),
      SettingTopic('从文件恢复', '其他操作'),
    ],
    SettingsSymbol.feedback => const [
      SettingTopic('加入交流群', '联系我们', ['加入QQ群与其他用户交流', 'QQ']),
      SettingTopic('加入频道', '联系我们', ['加入QQ频道与其他用户交流', 'QQ']),
      feedback,
      SettingTopic('前往GitHub反馈', '反馈与建议', ['Issues']),
      SettingTopic.link(SettingsTarget.feedbackHistory, '我的反馈'),
      SettingTopic.link(SettingsTarget.roadmap, '查看开发进度', '开发进度', [
        '开发进度',
        'Bug',
        '修复',
        '新功能',
      ]),
    ],
    SettingsSymbol.update => [
      const SettingTopic('检查更新'),
      if (store) const SettingTopic('前往应用商店更新'),
      const SettingTopic.link(SettingsTarget.updatePreferences, '更新设置'),
      const SettingTopic.link(
        SettingsTarget.updatePreferences,
        '更新通道',
        '更新设置',
        ['稳定版', 'Beta'],
      ),
      const SettingTopic.link(SettingsTarget.updatePreferences, '下载源', '更新设置', [
        '选择应用更新的下载仓库',
        'GitHub',
        'Gitee',
      ]),
      const SettingTopic.link(
        SettingsTarget.updatePreferences,
        '自动检查更新',
        '更新设置',
        ['启动时自动检查是否有新版本', '自动更新'],
      ),
      const SettingTopic.link(
        SettingsTarget.updatePreferences,
        '更新提醒',
        '更新设置',
        ['发现新版本时弹出提醒'],
      ),
    ],
    SettingsSymbol.support => const [],
    SettingsSymbol.about => const [
      SettingTopic('应用语言', '', ['设置语言', '跟随系统']),
      SettingTopic('项目仓库', '', ['GitHub', 'Gitee']),
      SettingTopic.link(SettingsTarget.history, '更新日志'),
      SettingTopic.link(SettingsTarget.license, '开源协议', '', [
        '第三方开源许可',
        'AGPL',
      ]),
      SettingTopic.link(SettingsTarget.privacy, '隐私政策', '', ['撤回同意']),
      SettingTopic('特别致谢'),
      SettingTopic('功能日志录制', '', ['分享', '诊断', '崩溃']),
    ],
  };
}
