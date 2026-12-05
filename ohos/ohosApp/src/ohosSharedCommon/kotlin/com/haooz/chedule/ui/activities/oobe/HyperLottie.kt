package com.haooz.chedule.ui.activities.oobe

import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import com.haooz.chedule.data.platform.ioDispatcher
import com.haooz.chedule.ui.utils.decodeImageBitmapPng
import com.haooz.chedule.uishared.resources.Res
import kotlinx.coroutines.withContext
import kotlin.math.roundToInt

// 从 files/lottie 的原素材导出，按行排列，每格 192×192，30 帧/秒。
private const val FRAME_SIZE = 192
private const val COLUMNS = 8
private const val FRAMES_PER_SECOND = 30
private val frameCounts = mapOf("language" to 36, "terms" to 43, "basic_settings" to 47, "location" to 58)

/** 鸿蒙没有 Compottie 构件，按同一段动画的帧序列播放。 */
@Composable
internal fun HyperLottie(
    asset: String,
    modifier: Modifier = Modifier,
    active: Boolean = true,
) {
    val frameCount = frameCounts[asset] ?: return
    var atlas by remember(asset) { mutableStateOf<ImageBitmap?>(null) }
    var frame by remember(asset) { mutableIntStateOf(0) }
    LaunchedEffect(asset) {
        atlas = withContext(ioDispatcher) {
            runCatching { Res.readBytes("files/onboarding/$asset.png") }
                .getOrNull()?.let(::decodeImageBitmapPng)
        }
    }

    val bitmap = atlas ?: return
    LaunchedEffect(bitmap, active) {
        if (!active) return@LaunchedEffect
        frame = 0
        val start = withFrameNanos { it }
        val lastFrame = frameCount - 1
        while (frame < lastFrame) {
            frame = withFrameNanos { now ->
                ((now - start) * FRAMES_PER_SECOND / 1_000_000_000L).toInt().coerceAtMost(lastFrame)
            }
        }
    }

    Canvas(modifier) {
        val edge = size.minDimension.roundToInt()
        drawImage(
            image = bitmap,
            srcOffset = IntOffset((frame % COLUMNS) * FRAME_SIZE, (frame / COLUMNS) * FRAME_SIZE),
            srcSize = IntSize(FRAME_SIZE, FRAME_SIZE),
            dstOffset = IntOffset(((size.width - edge) / 2).roundToInt(), ((size.height - edge) / 2).roundToInt()),
            dstSize = IntSize(edge, edge),
            filterQuality = FilterQuality.Medium,
        )
    }
}
