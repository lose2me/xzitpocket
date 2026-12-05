package com.haooz.chedule.ui.utils

import androidx.compose.runtime.Composable
import com.haooz.nexio.ohos.OhosEnv
import androidx.compose.runtime.remember
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.toComposeImageBitmap
import org.jetbrains.skia.Bitmap
import org.jetbrains.skia.EncodedImageFormat
import org.jetbrains.skia.Image
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo

/**
 * `ui-shared` 平台抽象在鸿蒙端（ohosArm64）的实现。
 *
 * 口径：**能拿到真值的就给真值，拿不到的降级成「零/空」并写清后果** —— 不假装支持。
 * 参照 iOS 的原生实现。
 */

actual fun currentAppPlatform(): AppPlatform = AppPlatform.Ohos

/** 窗口宽度（dp）由窗口像素除以密度得到。 */
@Composable
actual fun screenWidthDp(): Int {
    val widthPx = LocalWindowInfo.current.containerSize.width.toFloat()
    val density = LocalDensity.current.density
    val widthDp = if (density > 0f) widthPx / density else widthPx
    return widthDp.toInt()
}

/** 窗口高度（dp）。同 [screenWidthDp]。 */
@Composable
actual fun screenHeightDp(): Int {
    val heightPx = LocalWindowInfo.current.containerSize.height.toFloat()
    val density = LocalDensity.current.density
    val heightDp = if (density > 0f) heightPx / density else heightPx
    return heightDp.toInt()
}

/**
 * 屏幕物理圆角实测值（px），读不到返回 null（由公共层统一兜 20dp）。
 *
 * 来自 ArkTS `Display.getRoundedCorner()`（API 17+，px，无需权限），经 `setAppEnv` 存入 [OhosEnv.screenCornerRadiusPx]。
 * 该 API 只给一个半径（API 23+ 的 `RoundedCorner[]` 才有分角数据，当前 SDK 拿不到），故四角同值；折叠屏 / 外接屏会有细微差别。
 */
@Composable
internal actual fun rememberMeasuredScreenCornerRadiiPx(): ScreenCornerRadiiPx? {
    val radiusPx = OhosEnv.screenCornerRadiusPx.toFloat()
    return remember(radiusPx) {
        if (radiusPx > 0f) ScreenCornerRadiiPx.uniform(radiusPx) else null
    }
}

/**
 * 收起原生键盘并清焦点。
 *
 * 空实现：鸿蒙的输入法由 ArkUI 管，Compose 里的 TextField 还没接原生 IME 桥
 * （等 `NexioApp` 真跑表单页时再接 ArkTS 的 `inputMethod`）。
 * 返回稳定的空 lambda，避免每次重组换实例导致下游 `LaunchedEffect` 重跑。
 */
@Composable
actual fun rememberNativeImeDismiss(): () -> Unit = remember { {} }

/**
 * 带原生 chrome 的屏幕快照。
 *
 * 返回 null = 「没有原生 chrome 需要额外录」，调用方沿用 Compose 自己录的 `GraphicsLayer` 快照 ——
 * 鸿蒙由 Compose 渲染页面装饰，与 Android 使用相同的布局逻辑。
 */
actual fun captureScreenWithNativeChrome(): ImageBitmap? = null

/**
 * ImageBitmap → PNG。
 *
 * 与 `OhosWallpaperBackend` 同一套 skia 编解码：CMP 只能读像素，编码器走 skia。
 * 这套 skia 没有 JPEG 编码器（调用即跳飞），所以固定 PNG。
 */
internal actual fun encodeImageBitmapPng(image: ImageBitmap): ByteArray? {
    val w = image.width
    val h = image.height
    if (w <= 0 || h <= 0) return null
    return runCatching {
        val pixels = IntArray(w * h)
        image.readPixels(
            buffer = pixels,
            startX = 0,
            startY = 0,
            width = w,
            height = h,
            bufferOffset = 0,
            stride = w,
        )
        val bytes = ByteArray(w * h * 4)
        for (i in pixels.indices) {
            val p = pixels[i]
            bytes[i * 4] = (p and 0xFF).toByte()
            bytes[i * 4 + 1] = ((p shr 8) and 0xFF).toByte()
            bytes[i * 4 + 2] = ((p shr 16) and 0xFF).toByte()
            bytes[i * 4 + 3] = ((p ushr 24) and 0xFF).toByte()
        }
        val bitmap = Bitmap().apply {
            allocN32Pixels(w, h)
            installPixels(bytes)
        }
        Image.makeFromBitmap(bitmap).encodeToData(EncodedImageFormat.PNG)?.bytes
    }.getOrNull()
}

/** PNG 字节 → ImageBitmap。 */
internal actual fun decodeImageBitmapPng(bytes: ByteArray): ImageBitmap? =
    runCatching { Image.makeFromEncoded(bytes).toComposeImageBitmap() }.getOrNull()
