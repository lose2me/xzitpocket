package com.haooz.chedule.i18n

/**
 * 首次启动引导文案。
 *
 * 中文取自小米开机引导（com.android.provision v17）的资源表原文，英文为对应翻译，
 * 保证与 HyperOS 引导页的措辞一致。
 */
object OnboardingStr {

    val brandName = L("掌上徐工", "掌上徐工")
    val back = L("返回", "Back", "返回", "返回", "戻る")
    val next = L("继续", "Continue", "繼續", "繼續", "続ける")
    val start = L("开始使用", "Get started", "開始使用", "開始使用", "使い始める")

    // ---- 设置语言 ----
    val languageTitle = L("设置语言", "Set language", "設定語言", "設定語言", "言語を設定")
    val languageDesc = L("选择您要使用的语言", "Choose the language you want to use", "選擇您要使用的語言", "選擇您要使用的語言", "使用する言語を選択してください")
    // 语言名一律用各自语言的原生写法：界面切到任何语言，这五项的写法都保持不变。
    val chinese = L("简体中文", "简体中文")
    val chineseTraditionalTw = L("繁體中文（台灣）", "繁體中文（台灣）")
    val chineseTraditionalHk = L("繁體中文（香港）", "繁體中文（香港）")
    val japanese = L("日本語", "日本語")
    val english = L("English", "English")

    val projectVersion = L(
        "Ver: %s  License: AGPL-3.0",
        "Ver: %s  License: AGPL-3.0",
        ja = "Ver: %s  ライセンス: AGPL-3.0",
    )
    val campusSignIn = L("统一身份认证", "University single sign-on", "統一身分驗證", "統一身分認證", "大学の統合認証")
    // ---- 基础设置 ----
    val basicTitle = L("基础设置", "Basic settings", "基礎設定", "基礎設定", "基本設定")
    val basicDesc = L("以下选项会作为应用的初始偏好，之后随时可以在设置里修改。", "The following options are your initial preferences. You can change them anytime in Settings.", "以下選項會作為應用程式的初始偏好，之後隨時可以在設定裡修改。", "以下選項會作為應用程式的初始偏好，之後隨時可以在設定裡修改。", "以下の項目はアプリの初期設定として使用されます。設定からいつでも変更できます。")

    // ---- 完成页 ----
    val finishDesc = L("设置已完成，开始安排你的课程吧。", "You're all set. Start planning your classes.", "設定已完成，開始安排你的課程吧。", "設定已完成，開始安排你的課程吧。", "設定が完了しました。授業の計画を始めましょう。")
}
