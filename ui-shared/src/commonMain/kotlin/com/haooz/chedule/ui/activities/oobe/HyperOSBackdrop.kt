/** HyperOS 4 实时背景的状态与平台入口。 */
package com.haooz.chedule.ui.activities.oobe

import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.Alignment
import androidx.compose.ui.graphics.BlurEffect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.haooz.chedule.i18n.OnboardingStr
import com.haooz.chedule.ui.components.text.miuix.Text
import com.haooz.chedule.uishared.resources.Res
import com.haooz.chedule.uishared.resources.xzit_welcome_logo
import com.haooz.softglass.platform.isRenderEffectSupported
import org.jetbrains.compose.resources.painterResource

internal class HyperOSBackdropState {
    /** AdmissionAnimator.mLightProgress（0 → 1，影响网格形变幅度）。 */
    var lightProgress by mutableFloatStateOf(0f)

    /** rippleMask：圆形揭示进度 / 不透明度。 */
    var rippleProgress by mutableFloatStateOf(0f)
    var rippleOpacity by mutableFloatStateOf(0f)

    /** rippleWave：白色光环扩散。 */
    var waveProgress by mutableFloatStateOf(0f)
    var waveOpacity by mutableFloatStateOf(0f)

    /** 光环中心 Y 比例：0.4425 → 0.5。 */
    var waveCenterY by mutableFloatStateOf(0.4425f)

    /** 字标（LogoOverlayView）：opacity / scale / Y（以 2608 高为参考的像素）/ 模糊半径。 */
    var logoOpacity by mutableFloatStateOf(0f)
    var logoScale by mutableFloatStateOf(0.848f)
    var logoYRef by mutableFloatStateOf(234f)
    var logoBlur by mutableFloatStateOf(0f)

    /** 进入语言页后光色收束到 #F7F7F7 的程度：0 正常流光，1 收束到位，返回时退回 0。 */
    var settingProgress by mutableFloatStateOf(0f)

    /** 玻璃按钮在根坐标系中的位置（像素），供按钮阴影/焦散使用。 */
    var buttonCenterX by mutableFloatStateOf(0f)
    var buttonCenterY by mutableFloatStateOf(0f)
    var buttonHalf by mutableFloatStateOf(0f)
    var buttonRadius by mutableFloatStateOf(0f)
    var buttonShadowAlpha by mutableFloatStateOf(1f)
}

/**
 * HyperOS 4 欢迎页实时背景入口；桌面 / iOS / 鸿蒙走 commonMain 的 SKSL 实现。
 * @param active 背景是否可见；false 时停逐帧重绘（画面已透明，视觉不变）。
 */
@Composable
internal fun HyperOSWelcomeBackdrop(
    state: HyperOSBackdropState,
    modifier: Modifier,
    active: Boolean = true,
    description: String? = null,
) {
    BoxWithConstraints(modifier) {
        val height = maxHeight
        PlatformHyperOSWelcomeBackdrop(state, Modifier.fillMaxSize(), active)
        if (active) {
            Column(
                modifier = Modifier.align(Alignment.Center).graphicsLayer {
                    alpha = state.logoOpacity
                    scaleX = state.logoScale
                    scaleY = state.logoScale
                    translationY = height.toPx() * (-0.065f + state.logoYRef / 2608f)
                    val radius = state.logoBlur
                    renderEffect = if (radius > 0.1f && isRenderEffectSupported()) {
                        BlurEffect(null, radius, radius, TileMode.Clamp)
                    } else null
                }.padding(horizontal = 24.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Image(
                    painter = painterResource(Res.drawable.xzit_welcome_logo),
                    contentDescription = null,
                    modifier = Modifier.size((height * 0.14f).coerceIn(48.dp, 108.dp)),
                )
                Text(
                    text = OnboardingStr.brandName(),
                    modifier = Modifier.padding(top = 12.dp).semantics { heading() },
                    fontSize = 34.sp,
                    fontWeight = FontWeight.SemiBold,
                    letterSpacing = 1.sp,
                    color = Color(0xFF14283C),
                    textAlign = TextAlign.Center,
                )
                if (description != null) {
                    Text(
                        text = description,
                        modifier = Modifier.padding(top = 12.dp),
                        fontSize = 14.sp,
                        lineHeight = 20.sp,
                        color = Color(0xFF455970),
                        textAlign = TextAlign.Center,
                    )
                }
            }
        }
    }
}

@Composable
internal expect fun PlatformHyperOSWelcomeBackdrop(
    state: HyperOSBackdropState,
    modifier: Modifier,
    active: Boolean = true,
)

/**
 * 平台原生玻璃按钮：反射调用 HyperOS 框架的 View.setMiGlass 等材质接口。
 * @return true 已使用平台玻璃（调用方无需 Compose 近似填充）；false 需回退。
 */
@Composable
internal expect fun HyperOSPlatformGlassButton(
    modifier: Modifier,
    alpha: Float,
    scale: Float,
    onClick: () -> Unit,
): Boolean

/** 语言卡片的 Compose 复刻参数；数值优先取 ROM 资源，失败用默认值。 */
internal data class HyperOSCardSpec(
    val cornerRadius: androidx.compose.ui.unit.Dp,
    val strokeWidth: androidx.compose.ui.unit.Dp,
    val height: androidx.compose.ui.unit.Dp,
    val paddingH: androidx.compose.ui.unit.Dp,
    val backgroundColor: androidx.compose.ui.graphics.Color,
    val textSize: androidx.compose.ui.unit.TextUnit,
    val textColor: androidx.compose.ui.graphics.Color,
)

/** 读取 ROM 卡片参数（仅 Android 返回；其他平台返回 null 用默认值）。 */
@Composable
internal expect fun rememberHyperOSCardSpec(): HyperOSCardSpec?
