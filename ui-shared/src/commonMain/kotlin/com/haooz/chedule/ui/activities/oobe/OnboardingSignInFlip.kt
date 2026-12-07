package com.haooz.chedule.ui.activities.oobe

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import com.haooz.nexioui.motion.ArcBendShape
import com.haooz.nexioui.motion.arcBend
import kotlin.math.PI
import kotlin.math.sin

internal const val OOBE_SIGN_IN_FLIP_MILLIS = 520

/** 旧协议页的翻转几何。正反面在 90° 时共用同一个可见窗口。 */
private class SignInFlipFrame(
    val button: Rect,
    val screenWidth: Float,
    private val screenHeight: Float,
) {
    var grow = 0f
        private set
    var swing = 0f
        private set
    var width = 0f
        private set
    var height = 0f
        private set
    var centerX = 0f
        private set
    var centerY = 0f
        private set

    val scale get() = (width / screenWidth).coerceAtLeast(0.0001f)

    fun update(p: Float) {
        grow = p * p * (3f - 2f * p)
        swing = button.width * 0.5f * sin(PI.toFloat() * p)
        width = button.width + (screenWidth - button.width) * grow
        height = button.height + (screenHeight - button.height) * grow
        centerX = button.center.x + (screenWidth / 2f - button.center.x) * grow + swing
        centerY = button.center.y + (screenHeight / 2f - button.center.y) * grow
    }
}

/** 背面按整屏排版，随着翻转展开认证页。 */
@Composable
internal fun OobeSignInFlipPage(
    button: Rect?,
    progress: () -> Float,
    content: @Composable () -> Unit,
) {
    val maxCurvePx = with(LocalDensity.current) { 110.dp.toPx() }
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val screenWidth = constraints.maxWidth.toFloat().coerceAtLeast(1f)
        val screenHeight = constraints.maxHeight.toFloat().coerceAtLeast(1f)
        val frame = remember(button, screenWidth, screenHeight) {
            button?.let { SignInFlipFrame(it, screenWidth, screenHeight) }
        }
        val flipModifier = if (frame != null) {
            val window = remember(frame, progress) { SignInFlipWindow(frame, progress) }
            Modifier
                .graphicsLayer {
                    val p = progress()
                    frame.update(p)
                    val visibleW = frame.width / frame.scale
                    val visibleH = frame.height / frame.scale
                    cameraDistance = screenWidth * 0.1f
                    transformOrigin = TransformOrigin(visibleW / (2f * screenWidth), visibleH / (2f * screenHeight))
                    rotationY = 180f * (1f - p)
                    scaleX = frame.scale
                    scaleY = frame.scale
                    translationX = frame.centerX - visibleW / 2f
                    translationY = frame.centerY - visibleH / 2f
                    alpha = if (p > 0.5f) 1f else 0f
                }
                .arcBend(
                    shape = ArcBendShape.RightShrink,
                    amplitude = { maxCurvePx * sin(PI.toFloat() * progress()) },
                    visible = { progress() > 0.5f },
                )
                .clip(window)
                .background(OobeBackgroundBrush)
        } else Modifier
        Box(Modifier.fillMaxSize().then(flipModifier)) { content() }
    }
}

/** 正面保留「继续」按钮及其玻璃采样，返回时翻回同一位置。 */
@Composable
internal fun Modifier.oobeSignInFlipButton(
    button: Rect,
    screenSize: IntSize,
    progress: () -> Float,
): Modifier {
    val width = screenSize.width.toFloat()
    val height = screenSize.height.toFloat()
    val frame = remember(button, width, height) { SignInFlipFrame(button, width, height) }
    return graphicsLayer {
        val p = progress()
        frame.update(p)
        cameraDistance = width * 0.1f
        rotationY = -180f * p
        scaleX = frame.width / button.width
        scaleY = frame.height / button.height
        translationX = frame.swing
        alpha = if (p <= 0.5f) 1f else 0f
    }
        .arcBend(
            shape = ArcBendShape.InwardOutward,
            amplitude = { 0.35f * sin(PI.toFloat() * progress()) },
            visible = { progress() <= 0.5f },
        )
}

private class SignInFlipWindow(
    private val frame: SignInFlipFrame,
    private val progress: () -> Float,
) : Shape {
    override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density): Outline {
        frame.update(progress())
        val width = frame.width / frame.scale
        val height = frame.height / frame.scale
        val corner = with(density) { 20.dp.toPx() } * (1f - frame.grow) / frame.scale
        return Outline.Rounded(RoundRect(Rect(0f, 0f, width, height), CornerRadius(corner)))
    }
}
