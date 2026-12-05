/** 应用内隐私政策。 */
package com.haooz.chedule.ui.activities

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.haooz.chedule.i18n.L
import com.haooz.chedule.i18n.L10n
import com.haooz.chedule.ui.components.pageTopExtra
import com.haooz.chedule.ui.components.text.miuix.Text as Text
import com.haooz.chedule.ui.utils.screenWidthDp
import com.haooz.softglass.shape.ContinuousRoundedRectangle
import com.haooz.nexioui.card.Card
import com.haooz.nexioui.scaffold.Scaffold
import com.haooz.nexioui.topappbar.CollapsibleTopAppBarDefaults
import com.haooz.nexioui.topappbar.SharedScrollBehavior
import com.haooz.nexioui.topappbar.collapsibleTopInset
import com.haooz.nexioui.theme.NexioTheme
import com.haooz.nexioui.overscroll.overScrollVertical
import com.haooz.nexioui.scrollhaptic.scrollEndHaptic

// 权限表第三列的「必需 / 可选」标签：数据与 PolicyTable 的着色判断复用同一实例
private val TAG_REQUIRED = L("必需", "Required", "必需", "必需", "必須")
private val TAG_OPTIONAL = L("可选", "Optional", "可選", "可選", "任意")

private val POLICY_SECTIONS: List<PolicySection> = listOf(
    PolicySection(
        title = L("一、引言与适用范围", "1. Introduction and Scope of Application", "一、引言與適用範圍", "一、引言與適用範圍", "1. はじめに・適用範囲"),
        blocks = listOf(
            PolicyBlock.Para(
                L("感谢您使用 掌上徐工（以下简称「本应用」）。我们深知个人信息对您的重要性，并按照《中华人民共和国个人信息保护法》《中华人民共和国网络安全法》《移动互联网应用程序信息服务管理规定》等法律法规的要求，遵循合法、正当、必要和诚信原则处理您的信息。", "Thank you for using xzitpocket (hereinafter referred to as “the App”). We fully recognize the importance of your personal information. In accordance with laws and regulations such as the Personal Information Protection Law of the People's Republic of China (PIPL), the Cybersecurity Law of the PRC, and the Provisions on the Administration of Mobile Internet Application Information Services, we process your information under the principles of legality, legitimacy, necessity, and good faith.", "感謝您使用 掌上徐工（以下簡稱「本應用」）。我們深知個人資訊對您的重要性，並按照《中華人民共和國個人資訊保護法》《中華人民共和國網路安全法》《移動網際網路應用程式資訊服務管理規定》等法律法規的要求，遵循合法、正當、必要和誠信原則處理您的資訊。", "感謝您使用 掌上徐工（以下簡稱「本應用」）。我們深知個人資訊對您的重要性，並按照《中華人民共和國個人資訊保護法》《中華人民共和國網絡安全法》《移動互聯網應用程式資訊服務管理規定》等法律法規的要求，遵循合法、正當、必要和誠信原則處理您的資訊。", "xzitpocket（以下「本アプリ」）をご利用いただきありがとうございます。個人情報の重要性を十分に認識し、《中華人民共和国個人情報保護法》《中華人民共和国サイバーセキュリティ法》《移動インターネットアプリケーション情報サービス管理規定》などの法令に基づき、合法・正当・必要・誠実の原則に従って情報を取り扱います。")
            ),
            PolicyBlock.Note(
                L("课表和外观设置默认保存在本机。使用校园服务时，您可在设置中登录学校账号。登录凭据保存在设备的安全存储中，并用于向学校服务发起您选择的操作。", "Your timetable and appearance settings are stored on your device by default. You can sign in with your school account in Settings to use campus services. Credentials are kept in device-protected storage where available and used to perform your selected actions with the school services.", "課表和外觀設定預設儲存於本機。使用校園服務時可在設定中登入學校帳號。登入憑證儲存於裝置的安全儲存空間，並用於向學校服務發起您選擇的操作。", "課表和外觀設定預設儲存於本機。使用校園服務時可在設定中登入學校帳號。登入憑證儲存於裝置的安全儲存空間，並用於向學校服務發起您選擇的操作。", "時間割と外観設定は既定で端末に保存されます。学内サービスの利用には、設定から学校アカウントでログインできます。認証情報は利用可能な保護ストレージに保存され、利用者が選択した操作のために学校のサービスへ送信されます。"),
            ),
        )
    ),
    PolicySection(
        title = L("二、开发者信息与联系方式", "2. Developer Information and Contact Details", "二、開發者資訊與聯絡方式", "二、開發者資訊與聯繫方式", "2. 開発者情報と連絡先"),
        blocks = listOf(
            PolicyBlock.Bullets(
                listOf(
                    L("应用名称：掌上徐工", "App name: xzitpocket", "應用名稱：掌上徐工", "應用名稱：掌上徐工", "アプリ名：xzitpocket"),
                    L("应用包名：live.xuda.xzitpocket", "App package name: live.xuda.xzitpocket", "應用包名：live.xuda.xzitpocket", "應用包名：live.xuda.xzitpocket", "アプリのパッケージ名：live.xuda.xzitpocket"),
                    L("官方网站：xuda.live", "Official website: xuda.live", "官方網站：xuda.live", "官方網站：xuda.live", "公式サイト：xuda.live"),
                )
            ),
            PolicyBlock.Para(
                L("项目源码与版本发布信息见官方网站。", "See the official website for source code and release information.", "專案原始碼與版本發布資訊見官方網站。", "項目源碼與版本發佈資訊見官方網站。", "ソースコードと公開バージョンの情報は公式サイトをご覧ください。"),
            ),
        )
    ),
    PolicySection(
        title = L("三、我们如何收集和使用信息", "3. How We Collect and Use Information", "三、我們如何收集和使用資訊", "三、我們如何收集和使用資訊", "3. 情報の収集と使用方法"),
        blocks = listOf(
            PolicyBlock.Sub(L("2. 位置信息（可选，用于天气）", "2. Location information (optional, for weather)", "2. 位置資訊（可選，用於天氣）", "2. 位置資訊（可選，用於天氣）", "2. 位置情報（任意、天気用）")),
            PolicyBlock.Para(
                L("本应用的「今日」页面提供天气展示。仅当您主动授权定位权限并使用天气功能时，我们才会获取您设备的大致/精确位置坐标，用于向天气服务商查询所在地天气；坐标仅用于该次天气查询，不会上传至开发者服务器用于其他用途。若您拒绝授权，天气卡片会提示需要定位，但不影响课程表等核心功能。您可随时在系统设置中关闭该权限。", "The “Today” page of the App offers a weather display. Only when you proactively grant the location permission and use the weather feature do we obtain your device's approximate/precise location coordinates, and only to query the weather at your location from the weather service provider. The coordinates are used solely for that weather query and are never uploaded to the developer's server for any other purpose. If you deny the permission, the weather card will indicate that location access is needed, but core features such as the timetable remain unaffected. You can turn this permission off in the system settings at any time.", "本應用的「今日」頁面提供天氣展示。僅當您主動授權定位許可權並使用天氣功能時，我們才會獲取您裝置的大致/精確位置座標，用於向天氣服務商查詢所在地天氣；座標僅用於該次天氣查詢，不會上傳至開發者伺服器用於其他用途。若您拒絕授權，天氣卡片會提示需要定位，但不影響課程表等核心功能。您可隨時在系統設定中關閉該許可權。", "本應用的「今日」頁面提供天氣展示。僅當您主動授權定位權限並使用天氣功能時，我們才會獲取您設備的大致/精確位置座標，用於向天氣服務商查詢所在地天氣；座標僅用於該次天氣查詢，不會上傳至開發者伺服器用於其他用途。若您拒絕授權，天氣卡片會提示需要定位，但不影響課程表等核心功能。您可隨時在系統設定中關閉該權限。", "本アプリの「今日」ページは天気表示を提供します。お客様が自ら位置情報の権限を付与し、天気機能を使用した場合にのみ、端末のおおよそ／正確な位置座標を取得し、気象サービス事業者へ現在地の天気を照会します。座標はその一回の天気照会にのみ使用され、開発者のサーバーへアップロードして他の目的に利用することはありません。権限を拒否された場合、天気カードは位置情報が必要であることを表示しますが、時間割などの主要機能には影響しません。権限はシステム設定からいつでもオフにできます。")
            ),
            PolicyBlock.Sub(L("3. 课表与课程数据（本地存储）", "3. Timetable and course data (stored locally)", "3. 課表與課程資料（本地儲存）", "3. 課表與課程數據（本地存儲）", "3. 時間割と授業データ（ローカル保存）")),
            PolicyBlock.Para(
                L("您创建、导入或编辑的课程、节次时间、周次、外观配色等数据，默认全部存储在您的设备本地。我们不会主动上传或读取您的课表内容。", "The courses you create, import, or edit, together with class-period times, week numbers, appearance colors, and similar data, are all stored locally on your device by default. We never proactively upload or read your timetable content.", "您建立、匯入或編輯的課程、節次時間、周次、外觀配色等資料，預設全部儲存在您的裝置本地。我們不會主動上傳或讀取您的課表內容。", "您創建、導入或編輯的課程、節次時間、周次、外觀配色等數據，默認全部存儲在您的設備本地。我們不會主動上傳或讀取您的課表內容。", "あなたが作成・インポート・編集した授業、時限の時刻、週、外観の配色などのデータは、既定ではすべてお使いのデバイス内に保存されます。時間割の内容をこちらから積極的にアップロードしたり読み取ったりすることはありません。")
            ),
            PolicyBlock.Sub(L("6. 备份、导入与导出文件", "6. Backup, import, and export files", "6. 備份、匯入與匯出檔案", "6. 備份、導入與導出檔案", "6. バックアップ、ファイルの読み込みと書き出し")),
            PolicyBlock.Para(
                L("当您使用本地备份、课表导出或导入功能时，相关文件会保存至您所选择的位置（如设备存储或系统分享目标）。这些文件由您自行保管，我们不会读取或上传。", "When you use local backup or the timetable export or import features, the relevant files are saved to the location you choose (such as device storage or a system share target). These files are kept under your own care, and we do not read or upload them.", "當您使用本地備份、課表匯出或匯入功能時，相關檔案會儲存至您所選擇的位置（如裝置儲存或系統分享目標）。這些檔案由您自行保管，我們不會讀取或上傳。", "當您使用本地備份、課表導出或導入功能時，相關檔案會保存至您所選擇的位置（如設備存儲或系統分享目標）。這些檔案由您自行保管，我們不會讀取或上傳。", "ローカルバックアップ、時間割の書き出し・読み込み機能を使用すると、関連ファイルはご自身が選択した場所（デバイスのストレージやシステムの共有先など）に保存されます。これらのファイルはご自身で管理され、当アプリが読み取ったりアップロードしたりすることはありません。")
            ),
            PolicyBlock.Sub(L("7. 校园账号与 Control 上报", "7. Campus Account and Control Reporting", "7. 校園帳號與 Control 回報", "7. 校園帳號與 Control 上報", "7. 学内アカウントと Control への送信")),
            PolicyBlock.Para(
                L(
                    "同意本政策并登录校园账号后，应用会向掌上徐工 Control 同步学号、姓名、学院、班级和专业（以教务可取得字段为准），以及应用生成的设备标识、公钥、应用版本、平台和启动、回到前台、登录、退出、打开校园服务的事件。校园账号密码、课表和成绩不会发给 Control。服务查询结果缓存于设备，退出校园账号时清除。",
                    "After you accept this policy and sign in to a campus account, the app sends your student number and available name, college, class and major to xzitpocket Control. It also sends an app-generated device ID, public key, app version, platform, and events for app launch, foreground, sign-in, sign-out, and opening campus services. Campus passwords, timetables, and grades are excluded. Cached service data stays on your device and is cleared at sign-out.",
                    "同意本政策並登入校園帳號後，應用程式會向掌上徐工 Control 同步學號、姓名、學院、班級和專業（以教務可取得欄位為準），以及應用程式產生的裝置識別碼、公鑰、版本、平台和啟動、回到前景、登入、登出、開啟校園服務的事件。校園帳號密碼、課表和成績不會傳給 Control。服務查詢結果快取在裝置，登出時清除。",
                ),
            ),
            PolicyBlock.Sub(L("8. 我们不会收集的信息", "8. Information we do not collect", "8. 我們不會收集的資訊", "8. 我們不會收集的資訊", "8. 収集しない情報")),
            PolicyBlock.Bullets(
                listOf(
                    L("身份证号和通讯录中的手机号；", "Government ID numbers and phone numbers from your contacts;", "身份證號和通訊錄中的手機號；", "身份證號和通訊錄中的手機號；", "身分証番号や連絡先の電話番号；"),
                    L("通讯录、短信、通话记录、相册照片与视频；", "Contacts, SMS messages, call logs, and photos or videos in your gallery;", "通訊錄、簡訊、通話記錄、相簿照片與影片；", "通訊錄、短信、通話記錄、相冊照片與視頻；", "連絡先、SMS、通話履歴、写真や動画；"),
                    L("原始硬件唯一标识（IMEI、MAC 地址、设备序列号等）；Android ID 仅在本地用于生成不可逆哈希，服务端不会收到原始值；", "Raw hardware-unique identifiers (IMEI, MAC address, device serial number, etc.); ANDROID_ID is used only locally to derive an irreversible hash, and the server never receives the raw value;", "原始硬體唯一標識（IMEI、MAC 地址、裝置序列號等）；Android ID 僅在本地用於生成不可逆雜湊，服務端不會收到原始值；", "原始硬件唯一標識（IMEI、MAC 地址、設備序列號等）；Android ID 僅在本地用於生成不可逆哈希，服務端不會收到原始值；", "ハードウェア固有の識別子（IMEI、MAC アドレス、デバイスシリアル番号など）の生データ。Android ID はローカルでのみ不可逆ハッシュの生成に使用し、サーバーには元の値を送信しません；"),
                    L("您在其他应用中的使用行为。", "Your usage behavior in other apps.", "您在其他應用中的使用行為。", "您在其他應用中的使用行為。", "他のアプリでの利用状況。"),
                )
            ),
        )
    ),
    PolicySection(
        title = L("四、应用权限清单及使用目的", "4. App Permissions and Their Purposes", "四、應用許可權清單及使用目的", "四、應用權限清單及使用目的", "4. アプリの権限一覧と使用目的"),
        blocks = listOf(
            PolicyBlock.Para(
                L("本应用仅在实现具体功能所必需的范围内申请系统权限。所有权限均在您同意本隐私政策之后、于您使用对应功能时按需申请；您可以随时在系统「设置 - 应用 - 掌上徐工 - 权限」中查看、授权或撤销。", "The App requests system permissions only within the scope necessary to implement specific features. All permissions are requested on demand, after you agree to this privacy policy and when you use the corresponding feature. You can view, grant, or revoke them at any time under the system's “Settings - Apps - xzitpocket - Permissions”.", "本應用僅在實現具體功能所必需的範圍內申請系統許可權。所有許可權均在您同意本隱私政策之後、於您使用對應功能時按需申請；您可以隨時在系統「設定 - 應用 - 掌上徐工 - 許可權」中檢視、授權或撤銷。", "本應用僅在實現具體功能所必需的範圍內申請系統權限。所有權限均在您同意本隱私政策之後、於您使用對應功能時按需申請；您可以隨時在系統「設定 - 應用 - 掌上徐工 - 權限」中查看、授權或撤銷。", "本アプリは、各機能の実現に必要な範囲でのみシステム権限を要求します。すべての権限は、本プライバシーポリシーに同意いただいた後、該当機能をご利用になる際に必要に応じて要求します。システムの「設定 - アプリ - xzitpocket - 権限」からいつでも確認・許可・取り消しができます。")
            ),
            PolicyBlock.Table(
                headers = listOf(
                    L("权限", "Permission", "許可權", "權限", "権限"),
                    L("使用目的", "Purpose", "使用目的", "使用目的", "利用目的"),
                    L("是否必需", "Required", "是否必需", "是否必需", "必須かどうか"),
                ),
                rows = listOf(
                    listOf(
                        L("INTERNET", "INTERNET", "INTERNET", "INTERNET", "INTERNET"),
                        L("访问网络用于查询天气、版本发布和校历。", "Internet access supports weather, release and calendar queries.", "網路用於查詢天氣、版本和校曆。", "網絡用於查詢天氣、版本和校曆。", "ネットワークは天気、公開バージョン、学校暦の取得に使用します。"),
                        TAG_REQUIRED,
                    ),
                    listOf(
                        L("ACCESS_NETWORK_STATE", "ACCESS_NETWORK_STATE", "ACCESS_NETWORK_STATE", "ACCESS_NETWORK_STATE", "ACCESS_NETWORK_STATE"),
                        L("读取网络连接状态，无网络时避免无效请求并给出提示。", "Reads the network connection state to avoid ineffective requests and show a notice when there is no network.", "讀取網路連線狀態，無網路時避免無效請求並給出提示。", "讀取網絡連接狀態，無網絡時避免無效請求並給出提示。", "ネットワーク接続状態を読み取り、オフライン時は無駄なリクエストを避けて通知します。"),
                        TAG_REQUIRED,
                    ),
                    listOf(
                        L("POST_NOTIFICATIONS", "POST_NOTIFICATIONS", "POST_NOTIFICATIONS", "POST_NOTIFICATIONS", "POST_NOTIFICATIONS"),
                        L("发送课前提醒、次日课程提醒、上课中等通知。", "Sends notifications such as pre-class reminders, next-day course reminders, and in-class alerts.", "傳送課前提醒、次日課程提醒、上課中等通知。", "發送課前提醒、次日課程提醒、上課中等通知。", "授業前のリマインダー、翌日の授業通知、授業中などの通知を送信します。"),
                        TAG_OPTIONAL,
                    ),
                    listOf(
                        L("VIBRATE", "VIBRATE", "VIBRATE", "VIBRATE", "VIBRATE"),
                        L("课程提醒通知的振动提示。", "Vibration feedback for course reminder notifications.", "課程提醒通知的振動提示。", "課程提醒通知的振動提示。", "授業リマインダー通知のバイブレーション設定です。"),
                        TAG_OPTIONAL,
                    ),
                    listOf(
                        L("POST_PROMOTED_NOTIFICATIONS", "POST_PROMOTED_NOTIFICATIONS", "POST_PROMOTED_NOTIFICATIONS", "POST_PROMOTED_NOTIFICATIONS", "POST_PROMOTED_NOTIFICATIONS"),
                        L("Android 16 及以上将「上课中」常驻提醒提升为实时更新通知展示；系统自动授予的普通权限，不涉及个人信息。", "On Android 16 and above, promotes the persistent “in class” reminder to a real-time updating notification. A normal permission granted automatically by the system; involves no personal information.", "Android 16 及以上將「上課中」常駐提醒提升為即時更新通知展示；系統自動授予的普通許可權，不涉及個人資訊。", "Android 16 及以上將「上課中」常駐提醒提升為實時更新通知展示；系統自動授予的普通權限，不涉及個人資訊。", "Android 16 以降では、「授業中」の常駐リマインダーをリアルタイム更新通知として表示します。システムにより自動付与される通常の権限で、個人情報は扱いません。"),
                        TAG_OPTIONAL,
                    ),
                    listOf(
                        L("SCHEDULE_EXACT_ALARM", "SCHEDULE_EXACT_ALARM", "SCHEDULE_EXACT_ALARM", "SCHEDULE_EXACT_ALARM", "SCHEDULE_EXACT_ALARM"),
                        L("按课程开始时间准时触发课前提醒；需在系统「闹钟和提醒」手动授权，未授权时自动降级为非精确提醒。", "Triggers pre-class reminders exactly at each course's scheduled start time. Requires manual authorization under the system's “Alarms & reminders” setting; without it, reminders automatically fall back to inexact alarms.", "按課程開始時間準時觸發課前提醒；需在系統「鬧鐘和提醒」手動授權，未授權時自動降級為非精確提醒。", "按課程開始時間準時觸發課前提醒；需在系統「鬧鐘和提醒」手動授權，未授權時自動降級為非精確提醒。", "各授業の開始時刻に正確に授業前リマインダーを発行します。システムの「アラームと通知」設定での手動許可が必要で、未許可の場合は精度の低いリマインダーに自動的に切り替わります。"),
                        TAG_OPTIONAL,
                    ),
                    listOf(
                        L("RECEIVE_BOOT_COMPLETED", "RECEIVE_BOOT_COMPLETED", "RECEIVE_BOOT_COMPLETED", "RECEIVE_BOOT_COMPLETED", "RECEIVE_BOOT_COMPLETED"),
                        L("设备重启后重新注册已设置的课程提醒，避免重启后提醒失效。", "Re-registers the configured course reminders after the device restarts, so that reminders do not stop working after a reboot.", "裝置重啟後重新註冊已設定的課程提醒，避免重啟後提醒失效。", "設備重啓後重新註冊已設定的課程提醒，避免重啓後提醒失效。", "端末再起動後に設定済みの授業リマインダーを再登録し、再起動で通知が効かなくなるのを防ぎます。"),
                        TAG_OPTIONAL,
                    ),
                    listOf(
                        L("ACCESS_NOTIFICATION_POLICY", "ACCESS_NOTIFICATION_POLICY", "ACCESS_NOTIFICATION_POLICY", "ACCESS_NOTIFICATION_POLICY", "ACCESS_NOTIFICATION_POLICY"),
                        L("实现「上课勿扰」，上课期间自动开启系统勿扰；需在系统「免打扰访问权限」单独授权。", "Enables “Do not disturb during class”, which automatically turns on the system Do Not Disturb mode during class. Requires separate authorization under the system's “Do Not Disturb access” setting.", "實現「上課勿擾」，上課期間自動開啟系統勿擾；需在系統「免打擾訪問許可權」單獨授權。", "實現「上課勿擾」，上課期間自動開啓系統勿擾；需在系統「免打擾訪問權限」單獨授權。", "「授業中のおやすみモード」を実現します。授業中にシステムのおやすみモードを自動で有効にします。システムの「おやすみモードへのアクセス許可」で個別に許可が必要です。"),
                        TAG_OPTIONAL,
                    ),
                    listOf(
                        L("MODIFY_AUDIO_SETTINGS", "MODIFY_AUDIO_SETTINGS", "MODIFY_AUDIO_SETTINGS", "MODIFY_AUDIO_SETTINGS", "MODIFY_AUDIO_SETTINGS"),
                        L("配合课程提醒通知的声音与静音相关设置。", "Works with the sound and mute related settings of course reminder notifications.", "配合課程提醒通知的聲音與靜音相關設定。", "配合課程提醒通知的聲音與靜音相關設定。", "授業リマインダー通知の音量・ミュート関連の設定と連動します。"),
                        TAG_OPTIONAL,
                    ),
                    listOf(
                        L("ACCESS_FINE_LOCATION / ACCESS_COARSE_LOCATION", "ACCESS_FINE_LOCATION / ACCESS_COARSE_LOCATION", "ACCESS_FINE_LOCATION / ACCESS_COARSE_LOCATION", "ACCESS_FINE_LOCATION / ACCESS_COARSE_LOCATION", "ACCESS_FINE_LOCATION / ACCESS_COARSE_LOCATION"),
                        L("仅在开启天气功能并授权后获取当前位置查询天气；不使用天气功能则不申请、不获取。", "Obtains the current location to query the weather only after the weather feature is enabled and the permission is granted. Not requested or obtained if the weather feature is not used.", "僅在開啟天氣功能並授權後獲取當前位置查詢天氣；不使用天氣功能則不申請、不獲取。", "僅在開啓天氣功能並授權後獲取當前位置查詢天氣；不使用天氣功能則不申請、不獲取。", "天気機能を有効にして許可した場合にのみ、現在地を取得して天気を検索します。天気機能を使用しない場合は、許可を求めず位置情報も取得しません。"),
                        TAG_OPTIONAL,
                    ),
                    listOf(
                        L("BLUETOOTH_SCAN / BLUETOOTH_CONNECT（Android 11 及以下为 BLUETOOTH / BLUETOOTH_ADMIN）", "BLUETOOTH_SCAN / BLUETOOTH_CONNECT (BLUETOOTH / BLUETOOTH_ADMIN on Android 11 and below)", "BLUETOOTH_SCAN / BLUETOOTH_CONNECT（Android 11 及以下為 BLUETOOTH / BLUETOOTH_ADMIN）", "BLUETOOTH_SCAN / BLUETOOTH_CONNECT（Android 11 及以下為 BLUETOOTH / BLUETOOTH_ADMIN）", "BLUETOOTH_SCAN / BLUETOOTH_CONNECT（Android 11 以下では BLUETOOTH / BLUETOOTH_ADMIN）"),
                        L("将课表导出到你的蓝牙设备（如手表、手环）时扫描并连接该设备；扫描已声明不用于推断位置，不导出则不申请。", "Scans for and connects to your Bluetooth device (such as a watch or band) when exporting the timetable to it. The scan is declared not to be used for inferring location, and the permission is not requested unless you export.", "將課表匯出到你的藍牙裝置（如手錶、手環）時掃描並連線該裝置；掃描已宣告不用於推斷位置，不匯出則不申請。", "將課表導出到你的藍牙設備（如手錶、手環）時掃描並連接該設備；掃描已聲明不用於推斷位置，不導出則不申請。", "時間割を Bluetooth 対応端末（スマートウォッチやバンドなど）に書き出す際、その端末をスキャンして接続します。スキャンは位置情報の推定に使用しないと宣言されており、書き出さない場合は権限を要求しません。"),
                        TAG_OPTIONAL,
                    ),
                    listOf(
                        L("READ_CALENDAR / WRITE_CALENDAR", "READ_CALENDAR / WRITE_CALENDAR", "READ_CALENDAR / WRITE_CALENDAR", "READ_CALENDAR / WRITE_CALENDAR", "READ_CALENDAR / WRITE_CALENDAR"),
                        L("将课程同步到系统日历、并避免重复写入；仅在你主动使用「同步到日历」时申请，可随时在系统设置中撤销。", "Syncs courses into the system calendar and avoids duplicate entries. Requested only when you actively use “Sync to calendar”, and can be revoked in the system settings at any time.", "將課程同步到系統日曆、並避免重複寫入；僅在你主動使用「同步到日曆」時申請，可隨時在系統設定中撤銷。", "將課程同步到系統日曆、並避免重複寫入；僅在你主動使用「同步到日曆」時申請，可隨時在系統設定中撤銷。", "授業をシステムカレンダーに同期し、重複登録を防ぎます。権限は「カレンダーに同期」をあなたが使用したときにのみ要求し、システム設定からいつでも取り消せます。"),
                        TAG_OPTIONAL,
                    ),
                    listOf(
                        L("FOREGROUND_SERVICE / FOREGROUND_SERVICE_SPECIAL_USE / WAKE_LOCK", "FOREGROUND_SERVICE / FOREGROUND_SERVICE_SPECIAL_USE / WAKE_LOCK", "FOREGROUND_SERVICE / FOREGROUND_SERVICE_SPECIAL_USE / WAKE_LOCK", "FOREGROUND_SERVICE / FOREGROUND_SERVICE_SPECIAL_USE / WAKE_LOCK", "FOREGROUND_SERVICE / FOREGROUND_SERVICE_SPECIAL_USE / WAKE_LOCK"),
                        L("保障课程提醒触发与桌面小组件刷新在后台可靠运行。", "Keeps course reminder triggering and home-screen widget refreshes running reliably in the background.", "保障課程提醒觸發與桌面小元件重新整理在後臺可靠執行。", "保障課程提醒觸發與桌面小組件刷新在後台可靠運行。", "授業リマインダーの発動とホーム画面ウィジェットの更新をバックグラウンドで確実に動作させます。"),
                        TAG_OPTIONAL,
                    ),
                    listOf(
                        L("REQUEST_IGNORE_BATTERY_OPTIMIZATIONS", "REQUEST_IGNORE_BATTERY_OPTIMIZATIONS", "REQUEST_IGNORE_BATTERY_OPTIMIZATIONS", "REQUEST_IGNORE_BATTERY_OPTIMIZATIONS", "REQUEST_IGNORE_BATTERY_OPTIMIZATIONS"),
                        L("引导你在系统设置中允许本应用后台运行，避免省电策略导致提醒被延迟或拦截；需你手动确认。", "Guides you to allow the App to run in the background in the system settings, so that battery-saving policies do not delay or block reminders. Requires your manual confirmation.", "引導你在系統設定中允許本應用後臺執行，避免省電策略導致提醒被延遲或攔截；需你手動確認。", "引導你在系統設定中允許本應用後台運行，避免省電策略導致提醒被延遲或攔截；需你手動確認。", "システム設定で本アプリのバックグラウンド動作を許可するよう案内します。省電力設定によるリマインダーの遅延・ブロックを防ぐためです。手動での確認が必要です。"),
                        TAG_OPTIONAL,
                    ),
                    listOf(
                        L("WRITE_EXTERNAL_STORAGE（仅 Android 9 及以下）", "WRITE_EXTERNAL_STORAGE (Android 9 and below only)", "WRITE_EXTERNAL_STORAGE（僅 Android 9 及以下）", "WRITE_EXTERNAL_STORAGE（僅 Android 9 及以下）", "WRITE_EXTERNAL_STORAGE（Android 9 以下のみ）"),
                        L("将课表备份与导出文件写入设备存储；Android 10 及以上无需该权限。", "Writes timetable backups and exported files to device storage. Not needed on Android 10 and above.", "將課表備份與匯出檔案寫入裝置儲存；Android 10 及以上無需該許可權。", "將課表備份與導出檔案寫入設備存儲；Android 10 及以上無需該權限。", "時間割のバックアップや書き出しファイルをデバイスのストレージに保存します。Android 10 以降ではこの権限は不要です。"),
                        TAG_OPTIONAL,
                    ),
                    listOf(
                        L("REQUEST_INSTALL_PACKAGES", "REQUEST_INSTALL_PACKAGES", "REQUEST_INSTALL_PACKAGES", "REQUEST_INSTALL_PACKAGES", "REQUEST_INSTALL_PACKAGES"),
                        L("仅当你主动检查并选择更新时，用于下载并安装新版本安装包。", "Used to download and install the new version package only when you actively check for updates and choose to install one.", "僅當你主動檢查並選擇更新時，用於下載並安裝新版本安裝包。", "僅當你主動檢查並選擇更新時，用於下載並安裝新版本安裝包。", "あなたが自ら更新を確認し、インストールを選んだ場合にのみ、新しいバージョンのインストールパッケージをダウンロード・インストールするために使用します。"),
                        TAG_OPTIONAL,
                    ),
                    listOf(
                        L("Shizuku 授权（非系统权限）", "Shizuku authorization (not a system permission)", "Shizuku 授權（非系統許可權）", "Shizuku 授權（非系統權限）", "Shizuku の許可（システム権限ではありません）"),
                        L("需你自行安装 Shizuku 并在其中授权，用于超级岛 / 灵动岛通知的进阶展示。", "Requires you to install Shizuku yourself and grant authorization within it; used for the advanced display of Super Island / Dynamic Island notifications.", "需你自行安裝 Shizuku 並在其中授權，用於超級島 / 靈動島通知的進階展示。", "需你自行安裝 Shizuku 並在其中授權，用於超級島 / 靈動島通知的進階展示。", "Shizuku を自分でインストールし、アプリ内で許可する必要があります。スーパーアイランド／ダイナミックアイランド通知の高度な表示に使用します。"),
                        TAG_OPTIONAL,
                    ),
                )
            ),
            PolicyBlock.Para(
                L("标注为「可选」的权限，拒绝授权不影响课程表查看、课程管理等核心功能，仅会导致对应的附加功能不可用。", "For permissions marked “Optional”, declining authorization does not affect core features such as viewing your timetable or managing courses; it only makes the corresponding extra features unavailable.", "標註為「可選」的許可權，拒絕授權不影響課程表檢視、課程管理等核心功能，僅會導致對應的附加功能不可用。", "標註為「可選」的權限，拒絕授權不影響課程表查看、課程管理等核心功能，僅會導致對應的附加功能不可用。", "「任意」と表示された権限は、許可しなくても時間割の閲覧や授業管理などの主要機能には影響せず、該当する追加機能のみが利用できなくなります。")
            ),
        )
    ),
    PolicySection(
        title = L("五、第三方服务清单", "5. Third-Party Services", "五、第三方服務清單", "五、第三方服務清單", "5. サードパーティサービス一覧"),
        blocks = listOf(
            PolicyBlock.Para(
                L("为实现特定功能，本应用在您使用相关功能时会与以下第三方服务通信。这些服务仅接收完成功能所必需的信息，各服务方对其信息处理行为负责，请同时参阅其各自的隐私政策。", "To deliver specific features, the App communicates with the following third-party services when you use the corresponding features. Each service receives only the information necessary to complete the function in question; each provider is responsible for its own information processing, and we encourage you to also review their respective privacy policies.", "為實現特定功能，本應用在您使用相關功能時會與以下第三方服務通訊。這些服務僅接收完成功能所必需的資訊，各服務方對其資訊處理行為負責，請同時參閱其各自的隱私政策。", "為實現特定功能，本應用在您使用相關功能時會與以下第三方服務通信。這些服務僅接收完成功能所必需的資訊，各服務方對其資訊處理行為負責，請同時參閲其各自的隱私政策。", "特定の機能を実現するため、本アプリは該当機能をご利用の際に以下の第三者サービスと通信します。これらのサービスには機能の実行に必要な情報のみが送信され、各サービス提供者が情報の取り扱いに責任を負います。各サービスのプライバシーポリシーも併せてご確認ください。")
            ),
            PolicyBlock.Table(
                headers = listOf(
                    L("服务 / 提供方", "Service / Provider", "服務 / 提供方", "服務 / 提供方", "サービス / 提供元"),
                    L("用途", "Purpose", "用途", "用途", "用途"),
                    L("涉及的信息", "Information involved", "涉及的資訊", "涉及的資訊", "扱う情報"),
                ),
                rows = listOf(
                    listOf(
                        L("掌上徐工控制台", "XzitPocket Control", "掌上徐工控制台", "掌上徐工控制台", "XzitPocket コントロール"),
                        L("查询发布版本和本校校历", "Read the app release and school calendar", "查詢發布版本和校曆", "查詢發佈版本和校曆", "公開バージョンと学校暦を取得"),
                        L("公开配置请求", "Public configuration requests", "公開設定請求", "公開設定請求", "公開設定のリクエスト"),
                    ),
                    listOf(
                        L("天气服务（小米天气，weatherapi.market.xiaomi.com）", "Weather service (Mi Weather, weatherapi.market.xiaomi.com)", "天氣服務（小米天氣，weatherapi.market.xiaomi.com）", "天氣服務（小米天氣，weatherapi.market.xiaomi.com）", "天気サービス（Xiaomi 天気、weatherapi.market.xiaomi.com）"),
                        L("展示所在地天气", "Displays the weather at your location", "展示所在地天氣", "展示所在地天氣", "現在地の天気を表示します"),
                        L("经纬度坐标", "Latitude and longitude coordinates", "經緯度座標", "經緯度座標", "緯度・経度の座標"),
                    ),
                    listOf(
                        L("天气服务（中国天气网，d1.weather.com.cn）", "Weather service (China Weather Network, d1.weather.com.cn)", "天氣服務（中國天氣網，d1.weather.com.cn）", "天氣服務（中國天氣網，d1.weather.com.cn）", "天気サービス（中国天気網、d1.weather.com.cn）"),
                        L("展示所在地天气（可切换数据源）", "Displays the weather at your location (data source switchable)", "展示所在地天氣（可切換資料來源）", "展示所在地天氣（可切換數據源）", "現在地の天気を表示（データソースは切り替え可能）"),
                        L("定位解析得到的城市编码", "The city code resolved from your location", "定位解析得到的城市編碼", "定位解析得到的城市編碼", "位置情報から解決された都市コード"),
                    ),
                    listOf(
                        L("天气服务（Open-Meteo，api.open-meteo.com / air-quality-api.open-meteo.com）", "Weather service (Open-Meteo, api.open-meteo.com / air-quality-api.open-meteo.com)", "天氣服務（Open-Meteo，api.open-meteo.com / air-quality-api.open-meteo.com）", "天氣服務（Open-Meteo，api.open-meteo.com / air-quality-api.open-meteo.com）", "天気サービス（Open-Meteo、api.open-meteo.com / air-quality-api.open-meteo.com）"),
                        L("备用天气数据源与空气质量", "Fallback weather source and air quality", "備用天氣資料來源與空氣質量", "備用天氣數據源與空氣質素", "予備の天気データソースと大気品質"),
                        L("经纬度坐标", "Latitude and longitude coordinates", "經緯度座標", "經緯度座標", "緯度・経度の座標"),
                    ),
                )
            ),
            PolicyBlock.Note(
                L("天气查询按所选服务发送经纬度或城市编码。", "Weather lookups send coordinates or a city code to the selected provider.", "天氣查詢依所選服務傳送經緯度或城市代碼。", "天氣查詢按所選服務發送經緯度或城市代碼。", "天気検索では選択した提供元に緯度・経度または都市コードを送信します。"),
            ),
        )
    ),
    PolicySection(
        title = L("六、信息的存储与保护", "6. Storage and Protection of Information", "六、資訊的儲存與保護", "六、資訊的存儲與保護", "6. 情報の保存と保護"),
        blocks = listOf(
            PolicyBlock.Bullets(
                listOf(
                    L("安全措施：我们采用访问控制、传输与存储加密（在支持的链路上）等合理可行的安全措施保护信息安全，并限制内部人员对数据的访问。但请您理解，任何技术手段都无法保证绝对安全，请妥善保管您的设备与账户信息。", "Security measures: we adopt reasonably practicable security measures — such as access control and encryption of transmission and storage (on supported links) — to protect information security, and we restrict internal personnel's access to data. Please understand, however, that no technical measure can guarantee absolute security, so please keep your device and account information safe.", "安全措施：我們採用訪問控制、傳輸與儲存加密（在支援的鏈路上）等合理可行的安全措施保護資訊安全，並限制內部人員對資料的訪問。但請您理解，任何技術手段都無法保證絕對安全，請妥善保管您的裝置與賬戶資訊。", "安全措施：我們採用訪問控制、傳輸與存儲加密（在支持的鏈路上）等合理可行的安全措施保護資訊安全，並限制內部人員對數據的訪問。但請您理解，任何技術手段都無法保證絕對安全，請妥善保管您的設備與賬户資訊。", "セキュリティ対策：アクセス制御、通信・保存時の暗号化（対応している経路に限る）など、合理的に実行可能な対策を講じて情報の安全性を守り、社内担当者のデータアクセスを制限しています。ただし、いかなる技術的手段でも絶対的な安全を保証することはできませんので、デバイスとアカウント情報は大切に管理してください。"),
                )
            ),
        )
    ),
    PolicySection(
        title = L("七、信息的共享、转让与公开披露", "7. Sharing, Transfer, and Public Disclosure of Information", "七、資訊的共享、轉讓與公開披露", "七、資訊的共享、轉讓與公開披露", "7. 情報の共有・譲渡・公表"),
        blocks = listOf(
            PolicyBlock.Bullets(
                listOf(
                    L("转让：我们不会将您的信息转让给任何公司、组织或个人。", "Transfer: we do not transfer your information to any company, organization, or individual.", "轉讓：我們不會將您的資訊轉讓給任何公司、組織或個人。", "轉讓：我們不會將您的資訊轉讓給任何公司、組織或個人。", "譲渡：お客様の情報をいかなる企業、組織、個人にも譲渡しません。"),
                    L("公开披露：我们不会公开披露您的信息。仅在法律法规要求、司法机关或行政机关依法提出要求时，我们才可能依法提供必要的信息。", "Public disclosure: we do not publicly disclose your information. Only where laws and regulations so require, or where judicial or administrative authorities make a lawful request, may we provide the necessary information in accordance with the law.", "公開披露：我們不會公開披露您的資訊。僅在法律法規要求、司法機關或行政機關依法提出要求時，我們才可能依法提供必要的資訊。", "公開披露：我們不會公開披露您的資訊。僅在法律法規要求、司法機關或行政機關依法提出要求時，我們才可能依法提供必要的資訊。", "公表：当社はお客様の情報を公表しません。法令の定めがある場合、または司法機関・行政機関から法に基づく要請があった場合に限り、必要な情報を法に従って提供することがあります。"),
                )
            ),
        )
    ),
    PolicySection(
        title = L("八、您的权利", "8. Your Rights", "八、您的權利", "八、您的權利", "8. あなたの権利"),
        blocks = listOf(
            PolicyBlock.Para(
                L("在个人信息处理活动中，您依法享有以下权利，我们为您提供了实现途径：", "In personal information processing activities, you enjoy the following rights under the law, and we provide the means for you to exercise them:", "在個人資訊處理活動中，您依法享有以下權利，我們為您提供了實現途徑：", "在個人資訊處理活動中，您依法享有以下權利，我們為您提供了實現途徑：", "個人情報の取り扱いにおいて、法令に基づき以下の権利を有しており、その行使方法をご用意しています：")
            ),
            PolicyBlock.Bullets(
                listOf(
                    L("查阅与更正：您的课程表等数据均可在本应用内直接查看、编辑和修改。", "Access and correction: your timetable and other data can be viewed, edited, and modified directly within the App.", "查閱與更正：您的課程表等資料均可在本應用內直接檢視、編輯和修改。", "查閲與更正：您的課程表等數據均可在本應用內直接查看、編輯和修改。", "閲覧と訂正：お客様の時間割などのデータは、本アプリ内で直接閲覧・編集・修正できます。"),
                    L("删除：您可在应用内删除课程、课表及本地备份数据。", "Deletion: you can delete courses, timetables, and local backups within the App.", "刪除：您可在應用內刪除課程、課表及本地備份資料。", "刪除：您可在應用內刪除課程、課表及本地備份資料。", "削除：授業、時間割、ローカルバックアップをアプリ内で削除できます。"),
                    L("撤回授权：您可随时在系统「设置 - 应用 - 掌上徐工 - 权限」中关闭定位、通知等权限，或在应用内关闭天气、云同步等功能；也可在「关于」页点击「撤回同意」。", "Withdrawal of consent: you can turn off permissions such as location and notifications at any time under the system's “Settings - Apps - xzitpocket - Permissions”, or disable features such as weather and cloud sync within the App; you can also tap “Withdraw consent” on the “About” page.", "撤回授權：您可隨時在系統「設定 - 應用 - 掌上徐工 - 許可權」中關閉定位、通知等許可權，或在應用內關閉天氣、雲同步等功能；也可在「關於」頁點選「撤回同意」。", "撤回授權：您可隨時在系統「設定 - 應用 - 掌上徐工 - 權限」中關閉定位、通知等權限，或在應用內關閉天氣、雲同步等功能；也可在「關於」頁點擊「撤回同意」。", "同意の撤回：位置情報や通知などの権限は、システムの「設定 - アプリ - xzitpocket - 権限」でいつでもオフにできます。アプリ内で天気やクラウド同期などの機能をオフにすることもできます。「概要」ページの「同意を撤回する」をタップしても構いません。"),
                )
            ),
        )
    ),
    PolicySection(
        title = L("九、未成年人保护", "9. Protection of Minors", "九、未成年人保護", "九、未成年人保護", "9. 未成年者の保護"),
        blocks = listOf(
            PolicyBlock.Para(
                L("本应用主要面向高校学生等用户群体。若您是未满 14 周岁的未成年人，请务必在您的父母或其他监护人的指导下阅读本政策并决定是否使用本应用；若您是未成年人的监护人，请在未成年人使用本应用前向其说明本政策内容。我们不会主动收集未成年人的个人信息，如发现相关情况，我们将及时删除。", "The App is primarily intended for users such as college and university students. If you are a minor under the age of 14, please be sure to read this policy and decide whether to use the App under the guidance of your parents or other guardian; if you are the guardian of a minor, please explain this policy to them before they use the App. We do not proactively collect personal information from minors, and if we become aware of any such case, we will delete it promptly.", "本應用主要面向高校學生等使用者群體。若您是未滿 14 週歲的未成年人，請務必在您的父母或其他監護人的指導下閱讀本政策並決定是否使用本應用；若您是未成年人的監護人，請在未成年人使用本應用前向其說明本政策內容。我們不會主動收集未成年人的個人資訊，如發現相關情況，我們將及時刪除。", "本應用主要面向高校學生等用户羣體。若您是未滿 14 週歲的未成年人，請務必在您的父母或其他監護人的指導下閲讀本政策並決定是否使用本應用；若您是未成年人的監護人，請在未成年人使用本應用前向其説明本政策內容。我們不會主動收集未成年人的個人資訊，如發現相關情況，我們將及時刪除。", "本アプリは主に大学生などのユーザーを対象としています。14 歳未満の未成年の方は、必ず保護者または他の後見人の指導のもとで本ポリシーを読み、本アプリの利用可否を判断してください。未成年の保護者の方は、未成年の方が本アプリを使用する前に、本ポリシーの内容を説明してください。私たちは未成年の個人情報を積極的に収集することはありません。該当情報を発見した場合は、速やかに削除します。")
            ),
        )
    ),
    PolicySection(
        title = L("十、本政策的更新", "10. Updates to This Policy", "十、本政策的更新", "十、本政策的更新", "10. 本ポリシーの更新"),
        blocks = listOf(
            PolicyBlock.Para(
                L("我们可能会根据法律法规变化或业务调整适时更新本政策。更新后，我们会在本页面发布最新版本并更新「更新日期」。发生重大变更（收集范围、权限、第三方服务等实质变化）时，我们会在您下次启动时重新展示隐私政策同意页面，需您明确同意后方可继续使用；若您不同意，请停止使用并卸载本应用。", "We may update this policy from time to time in response to changes in laws and regulations or adjustments to our operations. After each update, we will publish the latest version on this page and refresh the “Last updated” date. In the event of material changes (substantive changes to what we collect, the permissions we request, or the third-party services we use), we will present the privacy consent screen again the next time you launch the App, and you must give explicit consent before continuing to use it; if you do not agree, please stop using and uninstall the App.", "我們可能會根據法律法規變化或業務調整適時更新本政策。更新後，我們會在本頁面釋出最新版本並更新「更新日期」。發生重大變更（收集範圍、許可權、第三方服務等實質變化）時，我們會在您下次啟動時重新展示隱私政策同意頁面，需您明確同意後方可繼續使用；若您不同意，請停止使用並解除安裝本應用。", "我們可能會根據法律法規變化或業務調整適時更新本政策。更新後，我們會在本頁面發佈最新版本並更新「更新日期」。發生重大變更（收集範圍、權限、第三方服務等實質變化）時，我們會在您下次啓動時重新展示隱私政策同意頁面，需您明確同意後方可繼續使用；若您不同意，請停止使用並卸載本應用。", "法令や運用方針の変更などに伴い、本ポリシーを随時更新する場合があります。更新後は最新版を本ページに掲載し、「更新日」を改定します。重大な変更（収集範囲、権限、第三者サービスなどの実質的な変更）があった場合、次回起動時にプライバシー政策への同意画面を再表示し、明示的な同意をいただいたうえでご利用継続となります。同意いただけない場合は、ご利用を中止しアプリをアンインストールしてください。")
            ),
            PolicyBlock.Sub(L("本次更新（2026 年 11 月 15 日）", "Changes in this update (November 15, 2026)", "本次更新（2026 年 11 月 15 日）", "本次更新（2026 年 11 月 15 日）", "今回の更新（2026 年 11 月 15 日）")),
            PolicyBlock.Bullets(
                listOf(
                    L("更新天气服务商清单：小米天气、中国天气网、Open-Meteo（含空气质量），并移除已下线的旧数据源；", "Updated the weather provider list: Mi Weather, China Weather Network, and Open-Meteo (including air quality), and removed the retired data sources;", "更新天氣服務商清單：小米天氣、中國天氣網、Open-Meteo（含空氣品質），並移除已下線的舊資料來源；", "更新天氣服務商清單：小米天氣、中國天氣網、Open-Meteo（含空氣質素），並移除已下線的舊資料來源；", "天気情報プロバイダーの一覧を更新しました：小米天気、中国天気網、Open-Meteo（大気質を含む）。また、提供を終了した旧データソースを削除しました；"),
                    L("版本发布与校历由掌上徐工控制台提供。", "Release information and the school calendar come from XzitPocket Control.", "版本發布與校曆由掌上徐工控制台提供。", "版本發佈與校曆由掌上徐工控制台提供。", "リリース情報と学校暦は XzitPocket コントロールから取得します。"),
                    L("权限清单补充蓝牙（课表导出到手表/手环）与日历读写（同步到系统日历）两项；", "Added two entries to the permission list: Bluetooth (exporting the timetable to a watch or band) and calendar read/write (syncing to the system calendar);", "權限清單補充藍牙（課程表匯出到手錶/手環）與日曆讀寫（同步到系統日曆）兩項；", "權限清單補充藍牙（課程表匯出到手錶/手環）與日曆讀寫（同步到系統日曆）兩項；", "権限一覧に Bluetooth（時間割の時計/ウェアラブルへのエクスポート）とカレンダーの読み書き（システムカレンダーへの同期）の2項目を追加しました；"),
                    L("因上述变更属实质性变更，隐私政策版本号递增，所有用户需重新阅读并同意后方可继续使用。", "Because these changes are material, the policy version has been incremented, and all users must review and agree again before continuing to use the App.", "由於上述變更屬實質性變更，隱私權政策版本號遞增，所有使用者需重新閱讀並同意後方可繼續使用。", "由於上述變更屬實質性變更，私隱政策版本號遞增，所有用戶需重新閱讀並同意後方可繼續使用。", "上記の変更は実質的な変更に該当するため、プライバシーポリシーのバージョンを上げました。すべてのユーザーは再読のうえ同意しないと、引き続き利用できません。"),
                )
            ),
        )
    ),
    PolicySection(
        title = L("十一、联系我们", "11. Contact Us", "十一、聯絡我們", "十一、聯繫我們", "11. お問い合わせ"),
        blocks = listOf(
            PolicyBlock.Para(
                L("如您对本政策有任何疑问、意见、建议或投诉，可通过以下方式与我们联系，我们将在收到后尽快处理：", "If you have any questions, comments, suggestions, or complaints about this policy, please contact us through the channels below, and we will handle your message as soon as possible after receiving it:", "如您對本政策有任何疑問、意見、建議或投訴，可通過以下方式與我們聯絡，我們將在收到後儘快處理：", "如您對本政策有任何疑問、意見、建議或投訴，可通過以下方式與我們聯繫，我們將在收到後儘快處理：", "本ポリシーについてご質問、ご意見、ご提案、ご苦情がある場合は、以下の方法でお問い合わせください。受け取り次第、できるだけ早く対応いたします。")
            ),
            PolicyBlock.Bullets(
                listOf(
                    L("开源仓库：github.com/lose2me/xzitpocket", "Open-source repository: github.com/lose2me/xzitpocket", "開源倉庫：github.com/lose2me/xzitpocket", "開源倉庫：github.com/lose2me/xzitpocket", "オープンソースリポジトリ：github.com/lose2me/xzitpocket"),
                )
            ),
        )
    ),
)

@Composable
fun PrivacyPolicyScreen(
    scrollBehavior: SharedScrollBehavior? = null,
) {

    val listState = rememberLazyListState()
    val isTablet = screenWidthDp() >= 600
    // 平板按屏宽在 20~128dp 间线性放大：600dp 屏=20dp，1200dp 及以上封顶 128dp
    val tabletHorizontalPadding = if (isTablet) {
        val widthDp = screenWidthDp()
        ((widthDp - 600).coerceIn(0, 600) / 600f * 108 + 20).dp
    } else 16.dp

    Scaffold(
        topBar = {}
    ) { paddingValues ->
        Box(
            modifier = Modifier
                .fillMaxSize()
        ) {
            LazyColumn(
                state = listState,
                modifier = Modifier
                    .fillMaxSize()
                    .overScrollVertical()
                    .scrollEndHaptic(
                        hapticFeedbackType = HapticFeedbackType.TextHandleMove
                    )
                    .collapsibleTopInset(scrollBehavior)
                    .then(
                        scrollBehavior?.let { Modifier.nestedScroll(it.nestedScrollConnection) }
                            ?: Modifier
                    ),
                contentPadding = PaddingValues(
                    start = tabletHorizontalPadding,
                    end = tabletHorizontalPadding,
                    top = paddingValues.calculateTopPadding() +
                        CollapsibleTopAppBarDefaults.CollapsedHeight +
                        pageTopExtra(isTablet, hasSmallTitle = false),
                    bottom = 60.dp
                ),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                item {
                    Column(modifier = Modifier.fillMaxWidth().padding(start = 14.dp, bottom = 8.dp)) {
                        Text(
                            text = L("掌上徐工 隐私政策", "xzitpocket Privacy Policy", "掌上徐工 隱私政策", "掌上徐工 隱私政策", "xzitpocket プライバシーポリシー")(),
                            fontSize = 24.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = NexioTheme.colorScheme.onSurface
                        )
                        Spacer(modifier = Modifier.height(10.dp))
                        Text(
                            text = L("生效日期：2026 年 10 月 2 日\n更新日期：2026 年 11 月 16 日", "Effective date: October 2, 2026\nLast updated: November 16, 2026", "生效日期：2026 年 10 月 2 日\n更新日期：2026 年 11 月 16 日", "生效日期：2026 年 10 月 2 日\n更新日期：2026 年 11 月 16 日", "施行日：2026 年 10 月 2 日\n更新日：2026 年 11 月 16 日")(),
                            fontSize = 13.sp,
                            color = NexioTheme.colorScheme.onSurfaceVariantActions
                        )
                    }
                }

                itemsIndexed(POLICY_SECTIONS, key = { index, _ -> "policy_section_$index" }) { _, section ->
                    PolicySectionCard(section)
                }

                item {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.Center,
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Text(
                            text = L("本政策自 2026 年 10 月 2 日起生效，最近更新于 2026 年 11 月 15 日 · 掌上徐工", "This policy is effective as of October 2, 2026 and was last updated on November 15, 2026 · xzitpocket", "本政策自 2026 年 10 月 2 日起生效，最近更新於 2026 年 11 月 15 日 · 掌上徐工", "本政策自 2026 年 10 月 2 日起生效，最近更新於 2026 年 11 月 15 日 · 掌上徐工", "本ポリシーは2026年10月2日から施行され、最終更新日は2026年11月15日です · xzitpocket")(),
                            fontSize = 12.sp,
                            color = NexioTheme.colorScheme.onSurfaceVariantActions,
                        )
                    }
                }
            }
        }
    }
}

@Composable
internal fun PolicySectionCard(section: PolicySection) {
    Card(
        modifier = Modifier.fillMaxWidth(),
        insideMargin = PaddingValues(0.dp)
    ) {
        Column(modifier = Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, top = 20.dp, bottom = 10.dp)) {
            Text(
                text = section.title(),
                fontSize = 17.sp,
                fontWeight = FontWeight.SemiBold,
                color = NexioTheme.colorScheme.onSurface
            )
            Spacer(modifier = Modifier.height(17.dp))
            section.blocks.forEach { block ->
                PolicyBlockView(block)
            }
        }
    }
}

@Composable
internal fun PolicyBlockView(block: PolicyBlock) {
    when (block) {
        is PolicyBlock.Para -> {
            Text(
                text = block.text(),
                fontSize = 14.sp,
                lineHeight = 23.sp,
                color = NexioTheme.colorScheme.onSurfaceVariantActions
            )
            Spacer(modifier = Modifier.height(12.dp))
        }

        is PolicyBlock.Sub -> {
            Spacer(modifier = Modifier.height(6.dp))
            Text(
                text = block.text(),
                fontSize = 15.sp,
                fontWeight = FontWeight.Medium,
                color = NexioTheme.colorScheme.onSurface
            )
            Spacer(modifier = Modifier.height(8.dp))
        }

        is PolicyBlock.Bullets -> {
            block.items.forEach { item ->
                Row(modifier = Modifier.fillMaxWidth().padding(bottom = 10.dp)) {
                    Box(
                        modifier = Modifier
                            .padding(top = 8.dp)
                            .width(5.dp)
                            .height(5.dp)
                            .background(
                                NexioTheme.colorScheme.primary,
                                ContinuousRoundedRectangle(2.5f.dp)
                            )
                    )
                    Spacer(modifier = Modifier.width(10.dp))
                    Text(
                        text = item(),
                        fontSize = 14.sp,
                        lineHeight = 23.sp,
                        color = NexioTheme.colorScheme.onSurfaceVariantActions
                    )
                }
            }
            Spacer(modifier = Modifier.height(6.dp))
        }

        is PolicyBlock.Note -> {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(
                        NexioTheme.colorScheme.primary.copy(alpha = 0.08f),
                        com.haooz.softglass.shape.ContinuousRoundedRectangle(12.dp)
                    )
                    .padding(16.dp)
            ) {
                Text(
                    text = block.text(),
                    fontSize = 13.sp,
                    lineHeight = 22.sp,
                    color = NexioTheme.colorScheme.onSurfaceVariantActions
                )
            }
            Spacer(modifier = Modifier.height(12.dp))
        }

        is PolicyBlock.Table -> {
            PolicyTable(block.rows)
        }

        is PolicyBlock.Code -> {
            Text(
                text = block.text,
                fontSize = 12.sp,
                lineHeight = 20.sp,
                fontFamily = FontFamily.Monospace,
                color = NexioTheme.colorScheme.onSurfaceVariantActions,
                modifier = Modifier
                    .fillMaxWidth()
                    .background(
                        NexioTheme.colorScheme.primary.copy(alpha = 0.08f),
                        com.haooz.softglass.shape.ContinuousRoundedRectangle(12.dp)
                    )
                    .padding(14.dp)
            )
            Spacer(modifier = Modifier.height(12.dp))
        }

        is PolicyBlock.Raw -> {
            Text(
                text = block.text,
                fontSize = 14.sp,
                lineHeight = 23.sp,
                color = NexioTheme.colorScheme.onSurfaceVariantActions
            )
            Spacer(modifier = Modifier.height(12.dp))
        }
    }
}

@Composable
private fun PolicyTable(rows: List<List<L10n>>) {
    Column(modifier = Modifier.fillMaxWidth()) {
        rows.forEachIndexed { index, row ->
            if (index > 0) {
                Spacer(modifier = Modifier.height(16.dp))
            } else {
                Spacer(modifier = Modifier.height(4.dp))
            }
            Column(modifier = Modifier.fillMaxWidth()) {
                // 第一列：权限 / 服务名
                Text(
                    text = row.getOrNull(0)?.invoke() ?: "",
                    fontSize = 14.sp,
                    fontWeight = FontWeight.Medium,
                    color = NexioTheme.colorScheme.onSurface
                )
                Spacer(modifier = Modifier.height(6.dp))
                // 第二列：用途说明
                Text(
                    text = row.getOrNull(1)?.invoke() ?: "",
                    fontSize = 13.sp,
                    lineHeight = 21.sp,
                    color = NexioTheme.colorScheme.onSurfaceVariantActions
                )
                // 第三列：必需 / 可选（权限表）
                val third = row.getOrNull(2)
                if (third === TAG_REQUIRED || third === TAG_OPTIONAL) {
                    Spacer(modifier = Modifier.height(8.dp))
                    Text(
                        text = third.invoke(),
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Medium,
                        color = if (third === TAG_REQUIRED) NexioTheme.colorScheme.primary
                        else NexioTheme.colorScheme.onSurfaceVariantActions
                    )
                }
            }
            if (index < rows.lastIndex) {
                Spacer(modifier = Modifier.height(16.dp))
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(1.dp)
                        .background(NexioTheme.colorScheme.onSurfaceVariantActions.copy(alpha = 0.12f))
                )
            }
        }
        Spacer(modifier = Modifier.height(12.dp))
    }
}
