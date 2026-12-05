package com.haooz.chedule.ui.navigation

/**
 * 应用内子页路由表（单宿主 + 显式路由；iOS 无 Activity，导航状态不能活在 Android back stack 里）。
 *
 * [id] 是持久化契约（`rememberSaveable` 重建用），改动已发布 id 须写迁移。
 *
 * 主界面（今日 / 课表）是常驻底座、不参与 save/restore，故不列入；[Settings] 为例外（二级页，状态均为临时 UI 态）。
 */
sealed interface AppRoute {

    /** 持久化标识；已发布 id 的改动约束见接口 KDoc。 */
    val id: String

    /** 设置（原主 pager 第三页，现为二级页）。 */
    data object Settings : AppRoute {
        override val id: String get() = "settings"
    }

    /** 课程表。 */
    data object ScheduleSettings : AppRoute {
        override val id: String get() = "schedule_settings"
    }

    /** 天气详情页（今日卡天气行的入口）。 */
    data object Weather : AppRoute {
        override val id: String get() = "weather"
    }

    /** 关于页。 */
    data object About : AppRoute {
        override val id: String get() = "about"
    }

    /** 更新日志。 */
    data object Changelog : AppRoute {
        override val id: String get() = "changelog"
    }

    /** 开源协议全文。 */
    data object License : AppRoute {
        override val id: String get() = "license"
    }

    /** 隐私政策全文。 */
    data object PrivacyPolicy : AppRoute {
        override val id: String get() = "privacy_policy"
    }

    /** 应用个性化。 */
    data object PreferenceSettings : AppRoute {
        override val id: String get() = "preference_settings"
    }

    /** 更新。 */
    data object UpdateSettings : AppRoute {
        override val id: String get() = "update_settings"
    }


    /** 备份与同步。 */
    data object ScheduleBackup : AppRoute {
        override val id: String get() = "schedule_backup"
    }

    /** 导入导出（顶部胶囊切换）。 */
    data object ImportExport : AppRoute {
        override val id: String get() = "import_export"
    }

    /** 桌面小部件引导（「桌面小部件」）。 */
    data object WidgetIntro : AppRoute {
        override val id: String get() = "widget_intro"
    }

    /** 课程提醒（「课程提醒」）。 */
    data object CourseReminder : AppRoute {
        override val id: String get() = "course_reminder"
    }

    /** 节假日与调休（「节假日与调休」）。 */
    data object HolidaySettings : AppRoute {
        override val id: String get() = "holiday_settings"
    }

    /** 上课时间（「上课时间」）。 */
    data object CourseTimeSettings : AppRoute {
        override val id: String get() = "course_time_settings"
    }

    /** 课程管理（「课程管理」）。 */
    data object CourseManage : AppRoute {
        override val id: String get() = "course_manage"
    }

    data class Campus(val destination: CampusDestination, val argument: String? = null) : AppRoute {
        override val id: String get() = "campus_" + destination.name.lowercase() + (argument?.let { ":$it" } ?: "")
    }

    companion object {
        /** 按 [id] 还原路由；未知 id 返回 null（版本回退/脏数据时由调用方兜底）。 */
        fun fromId(id: String): AppRoute? = when (id) {
            Settings.id -> Settings
            ScheduleSettings.id -> ScheduleSettings
            Weather.id -> Weather
            About.id -> About
            Changelog.id -> Changelog
            License.id -> License
            PrivacyPolicy.id -> PrivacyPolicy
            PreferenceSettings.id -> PreferenceSettings
            UpdateSettings.id -> UpdateSettings
            ScheduleBackup.id -> ScheduleBackup
            ImportExport.id -> ImportExport
            WidgetIntro.id -> WidgetIntro
            CourseReminder.id -> CourseReminder
            HolidaySettings.id -> HolidaySettings
            CourseTimeSettings.id -> CourseTimeSettings
            CourseManage.id -> CourseManage
            else -> CampusDestination.entries.firstOrNull { Campus(it).id == id.substringBefore(':') }
                ?.let { Campus(it, id.substringAfter(':', "").ifEmpty { null }) }
        }
    }
}
