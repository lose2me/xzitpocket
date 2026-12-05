package com.haooz.chedule.data.platform

/**
 * JVM 测试日志按级别分流，忽略调试日志，错误写入 stderr。
 */
actual fun platformLog(level: Int, tag: String, message: String, throwable: Throwable?) {
    if (level < LOG_LEVEL_INFO) return // v / d：项目当前 0 处使用 v，d 为调试流水
    val stream = if (level >= LOG_LEVEL_ERROR) System.err else System.out
    stream.println("[$tag] $message")
    throwable?.printStackTrace(stream)
}
