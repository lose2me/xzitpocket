package com.haooz.chedule.i18n

/**
 * androidApp 宿主层杂项文案（导入/导出、更新、崩溃日志、
 * 文件 SAF 通道、小组件状态、主页/设置注入层）。
 *
 * 与 CommonStr / BackupStr / ImportStr 等已有命名空间语义完全一致的字面量
 * 直接复用那边，不在这里重复定义。
 */
object AndroidMiscStr {

    // ---- 课表导入----

    val importFailed = L("导入失败", "Import failed", "匯入失敗", "導入失敗", "読み込みに失敗しました")
    val parseFailed = L("课程数据解析失败", "Failed to parse course data", "課程資料解析失敗", "課程數據解析失敗", "授業データの解析に失敗しました")
    val parseFailedN = L("课程数据解析失败：%s", "Failed to parse course data: %s", "課程資料解析失敗：%s", "課程數據解析失敗：%s", "授業データの解析に失敗しました：%s")
    val noCourseData = L("未获取到课程数据", "No course data received", "未獲取到課程資料", "未獲取到課程數據", "授業データを取得できませんでした")
    val unknownTeacher = L("未知教师", "Unknown teacher", "未知教師", "未知教師", "担当教員不明")
    val noLocation = L("未排地点", "No location", "未排地點", "未排地點", "場所未設定")

    // ---- 课表导出（ScheduleExport）----

    val serverErrorHttpN = L("服务器错误 HTTP %d", "Server error HTTP %d", "伺服器錯誤 HTTP %d", "伺服器錯誤 HTTP %d", "サーバーエラー HTTP %d")
    val scheduleDataInvalid = L("课表数据无效", "Invalid schedule data", "課表資料無效", "課表數據無效", "時間割データが無効です")
    val sharedScheduleName = L("分享的课表", "Shared schedule", "分享的課表", "分享的課表", "共有された時間割")
    val shareScheduleChooser = L("分享课表", "Share Schedule", "分享課表", "分享課表", "時間割を共有")
    val scheduleEmptyNoShareN = L("「%s」课表为空，无法分享", "\"%s\" is empty and cannot be shared", "「%s」課表為空，無法分享", "「%s」課表為空，無法分享", "「%s」の時間割は空のため共有できません")
    val shareFailedN = L("分享失败：%s", "Share failed: %s", "分享失敗：%s", "分享失敗：%s", "共有に失敗しました：%s")
    val saveImageFailed = L("生成课表图片失败", "Failed to generate the schedule image", "生成課表圖片失敗", "生成課表圖片失敗", "時間割画像の生成に失敗しました")
    val scheduleImageSaved = L("已保存到相册", "Saved to gallery", "已儲存到相簿", "已保存到相冊", "アルバムに保存しました")
    val networkErrorShort = L("网络错误", "Network error", "網路錯誤", "網絡錯誤", "ネットワークエラー")

    // ---- 应用更新（UpdateChecker / UpdateInstaller / AndroidUpdateController）----

    val logCheckDoneN = L("检查完成：channel=%s, hasUpdate=%s, remote=%s, local=%s", "Check done: channel=%s, hasUpdate=%s, remote=%s, local=%s", "檢查完成：channel=%s, hasUpdate=%s, remote=%s, local=%s", "檢查完成：channel=%s, hasUpdate=%s, remote=%s, local=%s", "チェック完了: channel=%s, hasUpdate=%s, remote=%s, local=%s")
    val logCheckUpdateFailed = L("检查更新失败", "Failed to check for updates", "檢查更新失敗", "檢查更新失敗", "更新の確認に失敗しました")
    val logReleaseNoApkN = L("release %s 未下发 APK 资产，下载时回源重查", "release %s shipped no APK asset; re-fetching at download time", "release %s 未下發 APK 資產，下載時回源重查", "release %s 未下發 APK 資產，下載時回源重查", "release %s に APK アセットが含まれていないため、ダウンロード時に再取得します")
    val logResolveUrlFoundN = L("回源解析到下载地址：%s channel=%s source=%s", "Resolved download URL: %s channel=%s source=%s", "回源解析到下載地址：%s channel=%s source=%s", "回源解析到下載地址：%s channel=%s source=%s", "ダウンロード元を解決しました：%s channel=%s source=%s")
    val logResolveUrlFailedN = L("未解析到 %s 的下载地址（缓存与回源均失败）source=%s", "No download URL resolved for %s (cache and re-fetch both failed) source=%s", "未解析到 %s 的下載地址（快取與回源均失敗）source=%s", "未解析到 %s 的下載地址（緩存與回源均失敗）source=%s", "%s のダウンロード URL を解決できませんでした（キャッシュ・回源ともに失敗）source=%s")
    val logSha256FailedN = L("SHA-256 计算失败：%s", "SHA-256 computation failed: %s", "SHA-256 計算失敗：%s", "SHA-256 計算失敗：%s", "SHA-256 の計算に失敗しました：%s")
    val apkIncompleteOrCorrupt = L("安装包不完整或已损坏", "The APK is incomplete or corrupted", "安裝包不完整或已損壞", "安裝包不完整或已損壞", "APK が不完全または破損しています")
    val apkCentralDirDamaged = L("安装包不完整（中央目录损坏）", "The APK is incomplete (central directory damaged)", "安裝包不完整（中央目錄損壞）", "安裝包不完整（中央目錄損壞）", "インストールパッケージが不完全です（セントラルディレクトリが破損）")
    val logApkParseErrorN = L("解析安装包异常：%s", "Exception while parsing the APK: %s", "解析安裝包異常：%s", "解析安裝包異常：%s", "インストールパッケージの解析中に例外が発生しました：%s")
    val apkParseFailedN = L("安装包解析失败：%s", "Failed to parse the APK: %s", "安裝包解析失敗：%s", "安裝包解析失敗：%s", "インストールパッケージの解析に失敗しました：%s")
    val apkParseFailedCorrupt = L("安装包解析失败：包体损坏", "Failed to parse the APK: package corrupted", "安裝包解析失敗：包體損壞", "安裝包解析失敗：包體損壞", "インストールパッケージの解析に失敗しました：パッケージが破損しています")
    val packageNameMismatchN = L("包名不匹配：%s", "Package name mismatch: %s", "包名不匹配：%s", "包名不匹配：%s", "パッケージ名が一致しません：%s")
    val signerMismatch = L("签名与已安装应用不一致", "Signature differs from the installed app", "簽名與已安裝應用不一致", "簽名與已安裝應用不一致", "署名がインストール済みアプリと一致しません")
    val apkVersionNotNewerNN = L("安装包版本(%d)不高于当前(%d)", "APK version (%d) is not newer than the current one (%d)", "安裝包版本(%d)不高於當前(%d)", "安裝包版本(%d)不高於當前(%d)", "インストールパッケージのバージョン(%d)が現在のもの(%d)より新しくありません")
    val digestCalcFailed = L("校验值计算失败", "Failed to compute the checksum", "校驗值計算失敗", "校驗值計算失敗", "チェックサムの計算に失敗しました")
    val digestMismatch = L("校验值不匹配，文件可能已损坏", "Checksum mismatch; the file may be corrupted", "校驗值不匹配，檔案可能已損壞", "校驗值不匹配，檔案可能已損壞", "チェックサムが一致しません。ファイルが破損している可能性があります")
    val logCleanPartN = L("清理下载中间态：%s", "Cleaned up partial download: %s", "清理下載中間態：%s", "清理下載中間態：%s", "ダウンロードの中途状態をクリア：%s")
    val logCleanCorruptApkN = L("清理损坏APK: %s 原因=%s", "Cleaned up corrupt APK: %s reason=%s", "清理損壞APK: %s 原因=%s", "清理損壞APK: %s 原因=%s", "破損した APK を削除しました: %s 理由=%s")
    val logCleanedApkN = L("已清理APK: %s complete=%s keepTag=%s", "Cleaned up APK: %s complete=%s keepTag=%s", "已清理APK: %s complete=%s keepTag=%s", "已清理APK: %s complete=%s keepTag=%s", "APK を削除しました: %s complete=%s keepTag=%s")
    val logCleanOldApksFailed = L("清理旧APK失败", "Failed to clean up old APKs", "清理舊APK失敗", "清理舊APK失敗", "古い APK の削除に失敗しました")
    val logLocalApkInvalidN = L("本地APK无效，已删除重下：%s 原因=%s", "Local APK invalid, deleted for re-download: %s reason=%s", "本地APK無效，已刪除重下：%s 原因=%s", "本地APK無效，已刪除重下：%s 原因=%s", "ローカル APK が無効なため削除して再ダウンロードしました: %s 理由=%s")
    val downloadUrlNotFound = L("未找到下载链接", "Download URL not found", "未找到下載連結", "未找到下載鏈接", "ダウンロードリンクが見つかりません")
    val apkDownloadIncompleteN = L("APK 下载不完整：%s/%s", "APK download incomplete: %s/%s", "APK 下載不完整：%s/%s", "APK 下載不完整：%s/%s", "APK のダウンロードが不完全です：%s/%s")
    val logNoContentLengthN = L("服务端未声明长度，改用解析级校验：%s", "Server sent no content length; falling back to parse-level verification: %s", "服務端未宣告長度，改用解析級校驗：%s", "服務端未聲明長度，改用解析級校驗：%s", "サーバーが長さを通知していないため、解析時の検証に切り替えます：%s")
    val apkVerifyFailedN = L("APK 校验失败：%s", "APK verification failed: %s", "APK 校驗失敗：%s", "APK 校驗失敗：%s", "APKの検証に失敗しました：%s")
    val apkFinalizeFailed = L("APK 落盘失败", "Failed to finalize the APK file", "APK 落盤失敗", "APK 落盤失敗", "APK の書き出しに失敗")
    val logSilentInstallFallbackN = L("静默安装失败，回退系统安装器：%s", "Silent install failed, falling back to the system installer: %s", "靜默安裝失敗，回退系統安裝器：%s", "靜默安裝失敗，回退系統安裝器：%s", "サイレントインストールに失敗したため、システムインストーラーに切り替えました：%s")
    val silentInstallFallback = L("静默安装失败，已改用系统安装器", "Silent install failed; switched to the system installer", "靜默安裝失敗，已改用系統安裝器", "靜默安裝失敗，已改用系統安裝器", "サイレントインストールに失敗したため、システムのインストーラーに切り替えました")
    val apkMissingReDownload = L("安装包不存在，请重新下载", "The APK file is missing; please download again", "安裝包不存在，請重新下載", "安裝包不存在，請重新下載", "インストールパッケージが見つかりません。再度ダウンロードしてください")
    val installFailedN = L("安装失败：%s", "Install failed: %s", "安裝失敗：%s", "安裝失敗：%s", "インストールに失敗しました：%s")

    // ---- Shizuku（ShizukuManager）----

    val shizukuUnavailable = L("Shizuku 不可用或未授权", "Shizuku is unavailable or not authorized", "Shizuku 不可用或未授權", "Shizuku 不可用或未授權", "Shizuku が利用できない、または許可されていません")
    val execError = L("执行异常", "Execution error", "執行異常", "執行異常", "実行エラー")
    val apkNotFoundN = L("APK 不存在：%s", "APK not found: %s", "APK 不存在：%s", "APK 不存在：%s", "APK が見つかりません: %s")
    val silentInstallSuccess = L("静默安装成功", "Silent install succeeded", "靜默安裝成功", "靜默安裝成功", "サイレントインストールに成功しました")

    // ---- 崩溃 / 轨迹日志（CrashLogHelper）----

    val recordingHeader = L("=== Nexio课程表 功能录制 ===", "=== Nexio Schedule feature recording ===", "=== Nexio課程表 功能錄製 ===", "=== Nexio課程表 功能錄製 ===", "=== Nexio時間割 機能録画 ===")
    val otherCrashesHeader = L("=== 其它崩溃记录 ===", "=== Other crash records ===", "=== 其它崩潰記錄 ===", "=== 其它崩潰記錄 ===", "=== その他のクラッシュ記録 ===")
    val noneEntry = L("(无)", "(none)", "(無)", "(無)", "(なし)")
    val recordingLogSubject = L("Nexio课程表功能录制日志", "Nexio Schedule feature recording log", "Nexio課程表功能錄製日誌", "Nexio課程表功能錄製日誌", "Nexio時間割 機能録画ログ")
    val fullContentInAttachment = L("…(完整内容见附件)", "… (full content in the attachment)", "…(完整內容見附件)", "…(完整內容見附件)", "…（全文は添付ファイルをご覧ください）")
    val shareRecordingChooser = L("分享录制日志", "Share Recording Log", "分享錄製日誌", "分享錄製日誌", "録画ログを共有")
    val crashTraceLogSubject = L("Nexio课程表崩溃/轨迹日志", "Nexio Schedule crash/trace log", "Nexio課程表崩潰/軌跡日誌", "Nexio課程表崩潰/軌跡日誌", "Nexio時間割のクラッシュ／トレースログ")
    val exportCrashLogChooser = L("导出崩溃日志", "Export Crash Log", "匯出崩潰日誌", "導出崩潰日誌", "クラッシュログを書き出す")
    val exportHeader = L("=== Nexio课程表 崩溃/轨迹日志导出 ===", "=== Nexio Schedule crash/trace log export ===", "=== Nexio課程表 崩潰/軌跡日誌匯出 ===", "=== Nexio課程表 崩潰/軌跡日誌導出 ===", "=== Nexio時間割 クラッシュ／トレースログのエクスポート ===")
    val localSessionHeader = L("=== 本机会话 ===", "=== Local session ===", "=== 本機會話 ===", "=== 本機會話 ===", "=== ローカルセッション ===")
    val traceWindowHeaderN = L("=== 功能轨迹（最近 %d 分钟） ===", "=== Feature trace (last %d min) ===", "=== 功能軌跡（最近 %d 分鐘） ===", "=== 功能軌跡（最近 %d 分鐘） ===", "=== 機能トレース（直近 %d 分） ===")
    val logcatHeader = L("=== Logcat（release 可能受 ROM 限制） ===", "=== Logcat (may be restricted by the ROM on release builds) ===", "=== Logcat（release 可能受 ROM 限制） ===", "=== Logcat（release 可能受 ROM 限制） ===", "=== Logcat（リリース版では ROM により制限される場合があります） ===")
    val noTraceInWindowN = L("(最近 %d 分钟无功能轨迹)", "(no feature trace in the last %d min)", "(最近 %d 分鐘無功能軌跡)", "(最近 %d 分鐘無功能軌跡)", "（直近 %d 分間に機能の痕跡なし）")
    val capturedCrashesHeaderN = L("=== 已捕获崩溃 (%d) ===", "=== Captured crashes (%d) ===", "=== 已捕獲崩潰 (%d) ===", "=== 已捕獲崩潰 (%d) ===", "=== 捕捉したクラッシュ (%d) ===")
    val noCrashRecords = L("(尚无 Java/Kotlin 崩溃记录。若为原生崩溃，请附上 logcat / 功能轨迹。)", "(no Java/Kotlin crash records yet. For native crashes, attach logcat / feature trace.)", "(尚無 Java/Kotlin 崩潰記錄。若為原生崩潰，請附上 logcat / 功能軌跡。)", "(尚無 Java/Kotlin 崩潰記錄。若為原生崩潰，請附上 logcat / 功能軌跡。)", "(Java/Kotlin のクラッシュ記録はまだありません。ネイティブクラッシュの場合は logcat / フィーチャートレースを添付してください。)")
    val moreCrashesN = L("…另有 %d 条未展开", "…%d more not shown", "…另有 %d 條未展開", "…另有 %d 條未展開", "…他 %d 件は折りたたみ中")
    val crashReportHeader = L("=== Nexio课程表 崩溃报告 ===", "=== Nexio Schedule crash report ===", "=== Nexio課程表 崩潰報告 ===", "=== Nexio課程表 崩潰報告 ===", "=== Nexio時間割 クラッシュレポート ===")

    // ---- 文件导入导出 / 备份 SAF 通道（AndroidScheduleFileController / AndroidBackupFileController）----

    val cannotReadSelectedFile = L("无法读取所选文件", "Cannot read the selected file", "無法讀取所選檔案", "無法讀取所選檔案", "選択したファイルを読み込めません")
    val cannotOpenFilePicker = L("无法唤起文件选择器", "Cannot open the file picker", "無法喚起檔案選擇器", "無法喚起檔案選擇器", "ファイル選択画面を開けません")
    val cannotWriteSelectedLocation = L("无法写入所选位置", "Cannot write to the selected location", "無法寫入所選位置", "無法寫入所選位置", "選択した場所に書き込めません")
    val exportSuccess = L("导出成功", "Export successful", "匯出成功", "導出成功", "エクスポートしました")
    val exportFailedN = L("导出失败：%s", "Export failed: %s", "匯出失敗：%s", "導出失敗：%s", "書き出しに失敗しました: %s")
    val backupDirNotWritableN = L("备份目录不可写：%s", "Backup directory is not writable: %s", "備份目錄不可寫：%s", "備份目錄不可寫：%s", "バックアップディレクトリに書き込めません：%s")
    val unknownTime = L("未知时间", "Unknown time", "未知時間", "未知時間", "時刻不明")
    val backupOverSizeLimit = L("备份文件超过8 MB限制", "Backup file exceeds the 8 MB limit", "備份檔案超過8 MB限制", "備份檔案超過8 MB限制", "バックアップファイルが 8 MB の制限を超えています")

    // ---- 小组件状态（TodayCoursesProvider）----

    val holidayNoCourses = L("假期中，暂无课程", "On break, no classes", "假期中，暫無課程", "假期中，暫無課程", "休暇中、授業はありません")
    val semesterNotStartedYet = L("学期暂未开始", "Semester not started yet", "學期暫未開始", "學期暫未開始", "学期はまだ始まっていません")
    val noCoursesTomorrow = L("明日无课", "No classes tomorrow", "明日無課", "明日無課", "明日は授業なし")
    val noCoursesToday = L("今日无课", "No classes today", "今日無課", "今日無課", "本日授業なし")
    val todayCoursesFinished = L("今日课程已上完", "Today's classes are over", "今日課程已上完", "今日課程已上完", "今日の授業はすべて終了")
    val minutesToEndN = L("%d分钟结束", "Ends in %d min", "%d分鐘結束", "%d分鐘結束", "あと%d分で終了")

    // ---- 主页 / 设置注入层（MainActivity / AndroidSettingsScreen / AppRouteContent）----

    val noImageSelected = L("未选择图片", "No image selected", "未選擇圖片", "未選擇圖片", "画像が選択されていません")
    val processingWallpaperWait = L("正在处理壁纸，请稍候", "Processing wallpaper, please wait", "正在處理桌布，請稍候", "正在處理壁紙，請稍候", "壁紙を処理中です。しばらくお待ちください")
    val processingWallpaper = L("正在处理壁纸…", "Processing wallpaper…", "正在處理桌布…", "正在處理壁紙…", "壁紙を処理中…")
    val wallpaperDecodeFailed = L("壁纸解码失败，请换一张图片", "Failed to decode the wallpaper; try another image", "桌布解碼失敗，請換一張圖片", "壁紙解碼失敗，請換一張圖片", "壁紙のデコードに失敗しました。別の画像を選んでください")
    val islandTestSent = L("已发送超级岛测试通知", "Super Island test notification sent", "已傳送超級島測試通知", "已發送超級島測試通知", "スーパーアイランドのテスト通知を送信しました")
    val liveActivityTestSent = L("已发送实时活动测试通知", "Live Activity test notification sent", "已傳送即時活動測試通知", "已發送實時活動測試通知", "ライブアクティビティのテスト通知を送信しました")
}
