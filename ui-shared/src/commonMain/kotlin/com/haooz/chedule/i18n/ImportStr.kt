package com.haooz.chedule.i18n

/** 课表导入与保存相关文案。 */
object ImportStr {
    val defaultRoutineName = L("作息方案", "Routine", "作息方案", "作息方案", "ルーチン")
    val unnamedCourse = L("未命名课程", "Unnamed course", "未命名課程", "未命名課程", "名前のない授業")
    val scheduleExists = L("课表「%s」已存在", "Schedule \"%s\" already exists", "課表「%s」已存在", "課表「%s」已存在", "時間割「%s」は既に存在します")
    val reorgNeedsStartDate =
        L("包含教学周重组的分享课表必须有有效开学日期", "A shared schedule with teaching-week reorganizations must have a valid semester start date", "包含教學周重組的分享課表必須有有效開學日期", "包含教學周重組的分享課表必須有有效開學日期", "授業週の再編を含む共有時間割には、有効な学期開始日が必要です")
    val coursesIncomplete = L("分享课表中的课程数据无法完整导入", "Not all courses in the shared schedule could be imported", "分享課表中的課程資料無法完整匯入", "分享課表中的課程數據無法完整導入", "共有された時間割の授業データをすべて読み込めませんでした")
    val reorgWeeksConflict = L("教学周重组规则与课表总周数冲突", "Teaching-week reorganization rules conflict with the schedule's total weeks", "教學周重組規則與課表總週數衝突", "教學周重組規則與課表總週數衝突", "教授週の再編成ルールが時間割の総週数と競合しています")
    val importSuccess = L("成功导入课表「%s」\n共 %d 门课程", "Imported schedule \"%s\"\n%d courses in total", "成功匯入課表「%s」\n共 %d 門課程", "成功導入課表「%s」\n共 %d 門課程", "時間割「%s」を読み込みました\n計 %d 科目")
    val importSuccessCompact = L("成功导入课表「%s」\n共%d门课程", "Imported schedule \"%s\"\n%d courses in total", "成功匯入課表「%s」\n共%d門課程", "成功導入課表「%s」\n共%d門課程", "時間割「%s」を読み込みました\n全%d科目")
    val importOverwritten = L("已覆盖课表「%s」\n共 %d 门课程", "Overwrote schedule \"%s\"\n%d courses in total", "已覆蓋課表「%s」\n共 %d 門課程", "已覆蓋課表「%s」\n共 %d 門課程", "時間割「%s」を上書きしました\n合計 %d 科目")
    val importOverwrittenCompact = L("已覆盖课表「%s」\n共%d门课程", "Overwrote schedule \"%s\"\n%d courses in total", "已覆蓋課表「%s」\n共%d門課程", "已覆蓋課表「%s」\n共%d門課程", "時間割「%s」を上書きしました\n計%d科目")
    val importFailedReason = L("导入失败：%s", "Import failed: %s", "匯入失敗：%s", "導入失敗：%s", "インポートに失敗：%s")
    val noCoursesParsed = L("未解析到课程数据", "No course data parsed", "未解析到課程資料", "未解析到課程數據", "授業データを解析できませんでした")
}
