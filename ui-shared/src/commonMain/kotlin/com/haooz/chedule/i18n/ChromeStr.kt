package com.haooz.chedule.i18n

/**
 * 课表主界面外壳（顶栏/底栏/侧栏/主界面弹窗/浮层）与路由壳页面的文案。
 * 与 [CommonStr] 语义一致的条目（确定/取消/删除等）直接引用 [CommonStr]，不在此重复。
 */
object ChromeStr {

    // ── 主界面确认/选择类弹窗 ──

    val deleteCourse = L("删除课程", "Delete Course", "刪除課程", "刪除課程", "授業を削除")
    val deleteThisWeekCourse = L("删除本周课程", "Delete This Week's Course", "刪除本週課程", "刪除本週課程", "今週の授業を削除")
    val deleteAllSummary = L("确定要删除「%s」的全部课程吗？\n此操作不可撤销。", "This will delete all sessions of “%s”.\nThis action cannot be undone.", "確定要刪除「%s」的全部課程嗎？\n此操作不可撤銷。", "確定要刪除「%s」的全部課程嗎？\n此操作不可撤銷。", "「%s」のすべての授業を削除してもよろしいですか？\nこの操作は取り消せません。")
    val deleteWeekSummary = L("确定要删除「%s」在第%d周的课程吗？\n此操作不可撤销。", "This will delete “%s” in Week %d.\nThis action cannot be undone.", "確定要刪除「%s」在第%d周的課程嗎？\n此操作不可撤銷。", "確定要刪除「%s」在第%d周的課程嗎？\n此操作不可撤銷。", "「%s」の第%d週の授業を削除しますか？\nこの操作は取り消せません。")
    val deleteAllWeeksLabel = L("删除全部周", "Delete All Weeks", "刪除全部周", "刪除全部周", "すべての週を削除")
    val deleteAllWeeksDesc = L("删除该课程的所有周次", "Delete the course from every week", "刪除該課程的所有周次", "刪除該課程的所有周次", "この授業のすべての週を削除します")
    val deleteOnlyThisWeekDesc = L("关闭则仅删除第%d周", "Turn off to delete only Week %d", "關閉則僅刪除第%d周", "關閉則僅刪除第%d周", "オフにすると第%d週のみ削除されます")

    val pasteCourse = L("粘贴课程", "Paste Course", "貼上課程", "粘貼課程", "授業を貼り付け")
    val pasteRangeSummary = L("选择「%s」的粘贴范围", "Choose the paste range for \"%s\"", "選擇「%s」的貼上範圍", "選擇「%s」的粘貼範圍", "「%s」の貼り付け範囲を選択")
    val allWeeks = L("全部周", "All Weeks", "全部周", "全部周", "すべての週")
    val currentWeekOption = L("当前周", "Current Week", "當前周", "當前周", "現在の週")

    // ── 顶栏与「更多」菜单 ──

    val jumpToWeek = L("跳转周数", "Jump to Week", "跳轉週數", "跳轉週數", "週へ移動")
    val jumpToDate = L("跳转日期", "Jump to Date", "跳轉日期", "跳轉日期", "日付に移動")
    val courseManage = L("课程管理", "Course Management", "課程管理", "課程管理", "授業の管理")
    val scheduleAppearance = L("课表外观", "Appearance", "課表外觀", "課表外觀", "時間割の外観")
    val todayIsDow = L("今天是%s", "Today is %s", "今天是%s", "今天是%s", "今日は%s")

    // ── 主内容层 ──

    /** 「回到今天/本周」浮动按钮上的单字徽标 */
    val todayBadge = L("今", "Now", "今", "今", "今")

    val pasteNoSpace = L("空间不足，无法粘贴", "Not enough space to paste", "空間不足，無法貼上", "空間不足，無法粘貼", "空き容量が不足しているため貼り付けられません")
    val pasteTargetOccupied = L("目标位置有课，无法粘贴", "Target slot is occupied, cannot paste", "目標位置有課，無法貼上", "目標位置有課，無法粘貼", "貼り付け先の時限に授業があるため、貼り付けできません")

    // ── 浮层与切换课表 loading ──

    val paste = L("粘贴", "Paste", "貼上", "粘貼", "貼り付け")
    val switching = L("切换中", "Switching", "切換中", "切換中", "切り替え中")

    // ── 底栏/侧栏导航 ──

    val schedule = L("课程表", "Schedule", "課程表", "課程表", "時間割")

    val switchSchedule = L("切换课表", "Switch Schedule", "切換課表", "切換課表", "時間割を切り替え")
    val navigationLabel = L("导航", "Navigation", "導航", "導航", "ナビゲーション")
    /** 平板侧栏「数据管理」分组。 */
    val dataManagement = L("数据管理", "Data Management", "資料管理", "數據管理", "データ管理")

    // ── 路由壳页面 ──

    /** 导入 / 导出合并页与设置页入口文案。 */
    val importExport = L("导入导出", "Import & Export", "匯入匯出", "導入導出", "読み込み・書き出し")

    val unknownVersion = L("未知版本", "Unknown version", "未知版本", "未知版本", "不明なバージョン")
    val appName = L("掌上徐工", "xzitpocket", "掌上徐工", "掌上徐工", "xzitpocket")

    val changelog = L("更新日志", "Changelog", "更新日誌", "更新日誌", "更新履歴")
    val openSourceLicenses = L("开源协议", "Open Source License", "開源協議", "開源協議", "オープンソースライセンス")
    val privacyPolicy = L("隐私政策", "Privacy Policy", "隱私政策", "隱私政策", "プライバシーポリシー")
    val communityFeedback = L("交流社区", "Community", "交流社群", "交流社群", "コミュニティ")

    val appPreferences = L("应用个性化", "Personalization", "應用個性化", "應用個性化", "アプリのパーソナライズ")
    val updateSettingsTitle = L("更新", "Update", "更新", "更新", "更新")

    /** 更新设置页（更新通道 / 下载源）。 */
    val updatePreferencesTitle = L("更新设置", "Update Settings", "更新設定", "更新設定", "更新設定")

    val updating = L("更新中", "Updating", "更新中", "更新中", "更新中")
    val holidaysTitle = L("节假日与调休", "Holidays & Adjusted Workdays", "節假日與調休", "節假日與調休", "祝日と振替休日")

    val widgetsTitle = L("桌面小部件", "Widgets", "桌面小部件", "桌面小部件", "ホーム画面ウィジェット")
    val addToHomeScreen = L("添加到桌面", "Add to Home Screen", "新增到桌面", "添加到桌面", "ホーム画面に追加")
    val addWidgetTitle = L("添加桌面小部件", "Add Home Screen Widget", "新增桌面小部件", "添加桌面小部件", "ホーム画面にウィジェットを追加")
    val widgetGuideIos = L("1. 长按主屏幕空白处\n2. 点击「编辑」→「添加小组件」\n3. 搜索「掌上徐工」\n4. 添加「课程表」，调整大小切换课程视图", "1. Touch and hold an empty area of the Home Screen\n2. Tap “Edit” → “Add Widget”\n3. Search for “xzitpocket”\n4. Add “Schedule”, resize it to switch course views", "1. 長按主螢幕空白處\n2. 點選「編輯」→「新增小元件」\n3. 搜尋「掌上徐工」\n4. 新增「課程表」，調整大小切換課程檢視", "1. 長按主屏幕空白處\n2. 點擊「編輯」→「添加小組件」\n3. 搜尋「掌上徐工」\n4. 添加「課程表」，調整大小切換課程視圖", "1. ホーム画面の空いている場所を長押し\n2. 「編集」→「ウィジェットを追加」をタップ\n3. 「xzitpocket」を検索\n4. 「時間割」を追加し、サイズを変更して授業表示を切り替え")
    val widgetGuideAndroid = L("1. 长按桌面空白处\n2. 选择「全部应用」内的「安卓小部件」\n3. 找到「掌上徐工」并添加", "1. Touch and hold an empty area of the Home Screen\n2. Choose “Widgets” under “All apps”\n3. Find “xzitpocket” and add it", "1. 長按桌面空白處\n2. 選擇「全部應用」內的「安卓小部件」\n3. 找到「掌上徐工」並新增", "1. 長按桌面空白處\n2. 選擇「全部應用」內的「安卓小部件」\n3. 找到「掌上徐工」並添加", "1. ホーム画面の空いている場所を長押し\n2. 「すべてのアプリ」内の「ウィジェット」を選択\n3. 「xzitpocket」を見つけて追加")

    val widgetGuideHarmony = L(
        "1. 长按桌面上的「掌上徐工」图标\n2. 点击「服务卡片」\n3. 选择课程表卡片并添加到桌面",
        "1. Touch and hold the xzitpocket icon on the Home Screen\n2. Tap Service cards\n3. Choose a schedule card and add it to the Home Screen",
        "1. 長按主畫面上的「掌上徐工」圖示\n2. 點選「服務卡片」\n3. 選擇課表卡片並新增到主畫面",
        "1. 長按桌面上的「掌上徐工」圖示\n2. 點擊「服務卡片」\n3. 選擇課程表卡片並添加到桌面",
        "1. ホーム画面の「xzitpocket」アイコンを長押し\n2. 「サービスカード」をタップ\n3. 時間割カードを選んでホーム画面に追加",
    )

    val testNotification = L("测试通知", "Test Notification", "測試通知", "測試通知", "テスト通知")
    val courseReminders = L("课程提醒", "Course Reminders", "課程提醒", "課程提醒", "授業リマインダー")

    val connected = L("已连接", "Connected", "已連線", "已連接", "接続済み")
    val testConnection = L("测试连接", "Test Connection", "測試連線", "測試連接", "接続テスト")

    /** %s = 能力名（口令导入 / 第三方来源显示名） */
    val platformUnsupported = L("当前平台不支持%s", "%s is not supported on this platform", "當前平臺不支援%s", "當前平台不支持%s", "このプラットフォームでは %s をサポートしていません")

    val scheduleBackup = L("本地备份", "Local Backup", "本機備份", "本地備份", "ローカルバックアップ")
    /** 导入导出页胶囊短标签。 */
    val importTab = L("导入", "Import", "匯入", "導入", "インポート")
    val exportTab = L("导出", "Export", "匯出", "導出", "エクスポート")

    val classTimeSettings = L("上课时间", "Class Time", "上課時間", "上課時間", "授業時間")
    val saveFailedRetry = L("保存失败，请重试", "Save failed, please try again", "儲存失敗，請重試", "保存失敗，請重試", "保存に失敗しました。もう一度お試しください")

    // ── 路由器 ──

    val routerNotProvided = L("LocalAppRouter 未提供：请在 MainActivity.setContent 最外层 CompositionLocalProvider", "LocalAppRouter is not provided: provide it via CompositionLocalProvider at the outermost level of MainActivity.setContent", "LocalAppRouter 未提供：請在 MainActivity.setContent 最外層 CompositionLocalProvider", "LocalAppRouter 未提供：請在 MainActivity.setContent 最外層 CompositionLocalProvider", "LocalAppRouter が提供されていません：MainActivity.setContent の最外層で CompositionLocalProvider を設定してください")
}
