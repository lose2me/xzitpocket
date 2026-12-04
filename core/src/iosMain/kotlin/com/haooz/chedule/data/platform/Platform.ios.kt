package com.haooz.chedule.data.platform
import kotlinx.cinterop.ExperimentalForeignApi
import kotlinx.cinterop.ByteVar
import kotlinx.cinterop.alloc
import kotlinx.cinterop.allocArray
import kotlinx.cinterop.memScoped
import kotlinx.cinterop.ptr
import kotlinx.cinterop.toKString
import kotlinx.cinterop.value
import platform.posix.size_tVar

// sysctl 系列已从 Apple 平台库移除且直接绑头文件会被弃用标注滤掉，
// 由自定义 cinterop 的 static inline 包装（apple-sysctl.def）暴露
import applesysctl.nexio_sysctlbyname

/**
 * iOS 实现：用 `sysctl` 读机型与系统版本。不走 `UIDevice`——它需要主线程，
 * 且裁剪后的 native target 也要能编；纯 posix 读取，线程安全。
 * - `hw.machine` → 机型标识（对应 Android `Build.MODEL`）
 * - `kern.osproductversion` → 系统版本（对应 `Build.VERSION.RELEASE`）
 * `brand` / `manufacturer` 恒为 "Apple"，`sdkLevel` 恒为 0（Android `Build.VERSION.SDK_INT` 语义）。
 */
@OptIn(ExperimentalForeignApi::class)
private fun sysctlString(name: String): String? = memScoped {
    val size = alloc<size_tVar>()
    if (nexio_sysctlbyname(name, null, size.ptr) != 0) return null
    if (size.value == 0uL) return null
    val buffer = allocArray<ByteVar>(size.value.toInt())
    if (nexio_sysctlbyname(name, buffer, size.ptr) != 0) return null
    buffer.toKString().takeIf { it.isNotBlank() }
}

actual fun currentDeviceInfo(): DeviceInfo = DeviceInfo(
    model = sysctlString("hw.machine") ?: "unknown",
    brand = "Apple",
    manufacturer = "Apple",
    osVersion = sysctlString("kern.osproductversion") ?: "unknown",
    sdkLevel = 0,
)
