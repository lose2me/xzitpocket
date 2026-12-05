package com.haooz.chedule.ui.activities.oobe

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.ContentScale
import com.haooz.chedule.uishared.resources.Res
import io.github.alexzhirkevich.compottie.Lottie
import io.github.alexzhirkevich.compottie.LottieCompositionSpec
import io.github.alexzhirkevich.compottie.rememberLottieComposition
import io.github.alexzhirkevich.compottie.rememberLottiePainter

/** 切回页面时复用已读取的 Lottie JSON。 */
private object LottieJson {
    private val cache = mutableMapOf<String, String>()

    suspend fun load(asset: String): String {
        cache[asset]?.let { return it }
        val text = Res.readBytes("files/lottie/$asset.json").decodeToString()
        cache[asset] = text
        return text
    }
}

/** 页面露出时播放一次并停在末帧，重新进入时从头播放。 */
@Composable
internal fun HyperLottie(
    asset: String,
    modifier: Modifier = Modifier,
    active: Boolean = true,
) {
    val json by produceState<String?>(initialValue = null, asset) {
        value = runCatching { LottieJson.load(asset) }.getOrNull()
    }
    val text = json ?: return
    val composition by rememberLottieComposition(LottieCompositionSpec.JsonString(text))
    val painter = rememberLottiePainter(
        composition = composition,
        isPlaying = active,
        restartOnPlay = true,
        iterations = 1,
        useCompositionFrameRate = true,
        clipToCompositionBounds = false,
    )
    Lottie(
        painter = painter,
        contentDescription = null,
        modifier = modifier,
        contentScale = ContentScale.Fit,
    )
}
