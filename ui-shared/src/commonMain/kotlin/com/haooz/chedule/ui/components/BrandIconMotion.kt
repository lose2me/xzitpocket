package com.haooz.chedule.ui.components

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import com.haooz.chedule.ui.utils.LocalPageVisible

/** 页面进入或从上层返回时，让应用图标淡入并恢复原大小。 */
@Composable
internal fun Modifier.animateBrandIconOnEntry(): Modifier {
    val visible = LocalPageVisible.current
    val progress = remember { Animatable(0f) }
    LaunchedEffect(visible) {
        if (visible) {
            progress.animateTo(1f, tween(360, easing = FastOutSlowInEasing))
        } else {
            progress.snapTo(0f)
        }
    }
    return graphicsLayer {
        alpha = progress.value
        val scale = 0.8f + 0.2f * progress.value
        scaleX = scale
        scaleY = scale
    }
}
