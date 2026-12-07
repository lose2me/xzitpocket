/**
 * 首次启动引导的页面层：语言页、设置页，以及两者之间的横向 3D 翻转。
 *
 * 语言页与设置页各自持有状态，互不共享；欢迎页与整体时序见 OnboardingFlow.kt。
 */
package com.haooz.chedule.ui.activities.oobe

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.BlurEffect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import com.haooz.chedule.data.repo.CourseRepository
import com.haooz.chedule.data.storage.AppStorage
import com.haooz.chedule.i18n.AppLanguage
import com.haooz.chedule.i18n.CommonStr
import com.haooz.chedule.i18n.L10n
import com.haooz.chedule.i18n.LanguagePref
import com.haooz.chedule.i18n.LanguageStore
import com.haooz.chedule.i18n.OnboardingStr
import com.haooz.chedule.i18n.PreferenceStr
import com.haooz.chedule.ui.activities.main.TabletTabTransitionSpec
import com.haooz.nexioui.textbutton.TextButton
import com.haooz.chedule.ui.basic.OverlayDropdownMenu
import com.haooz.chedule.ui.components.text.miuix.Text
import com.haooz.chedule.ui.utils.AppMaterialSettings
import com.haooz.chedule.ui.utils.KEY_TODAY_INFO_CARDS
import com.haooz.chedule.ui.utils.PredictiveBackSettings
import com.haooz.chedule.ui.utils.isAppDarkTheme
import com.haooz.chedule.ui.utils.screenWidthDp
import com.haooz.nexioui.window.isTabletWidth
import com.haooz.softglass.backdrop.GlassBackdrop
import com.haooz.softglass.backdrop.backdrops.layerBackdrop
import com.haooz.softglass.backdrop.backdrops.rememberLayerBackdrop
import com.haooz.softglass.platform.isRenderEffectSupported
import kotlinx.coroutines.delay
import com.haooz.nexioui.card.Card
import com.haooz.nexioui.dropdown.DropdownDefaults
import com.haooz.nexioui.dropdown.DropdownEntry
import com.haooz.nexioui.dropdown.DropdownItem
import com.haooz.nexioui.scaffold.Scaffold
import com.haooz.nexioui.icon.NexioIcons
import com.haooz.nexioui.icon.extended.ChevronBackward
import com.haooz.nexioui.switchpreference.SwitchPreference
import com.haooz.nexioui.motion.MORPH_BACKGROUND_DIM
import com.haooz.nexioui.navigationback.NavigationBackHandlerFor
import kotlin.time.Duration.Companion.milliseconds
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.DpOffset
import com.haooz.chedule.data.platform.CampusAccount
import com.haooz.chedule.ui.activities.campus.rememberCampusPasswordRecoveryState
import com.haooz.chedule.i18n.CampusStr
import com.haooz.chedule.uishared.resources.Res
import com.haooz.chedule.uishared.resources.oobe_sign_in
import com.haooz.chedule.ui.theme.AppNexioTheme
import com.haooz.chedule.ui.theme.rememberAppThemeColors
import com.haooz.chedule.ui.utils.LocalForcedDarkTheme
import com.haooz.nexioui.iconbutton.IconButton

/** 与设置页共用的偏好文件名。 */
private const val PREFS_APP = "app_preferences"

/** 默认首页的持久化取值，与设置页保持一致。 */
private const val HOMEPAGE_TODAY = "今日"
private const val HOMEPAGE_SCHEDULE = "课程表"

/** 引导页正文配色：浅色渐变底，固定黑字。 */
private val TitleColor = Color(0xFF000000)
private val SummaryColor = Color(0x66000000)

/** 引导页底色。语言卡翻成整屏页时翻转层要原样重铺一遍，故提为共用。 */
internal val OobeBackgroundBrush = Brush.verticalGradient(
    listOf(Color(0xFFE3EEFF), Color(0xFFEFF6FF), Color(0xFFF8FBFF)),
)

/**
 * 底色对应的实色（取渐变中间那一档）。
 *
 * 玻璃按钮采样的是页面这一层，必须有东西可采；完成页把渐变让给流光后，
 * 下面还得垫一层不透明的实色，否则玻璃采到的是透明。
 */
private val OobeBackgroundBase = Color(0xFFEFF6FF)

/**
 * OOBE 左右留白：手机沿用各元素的原值，平板按屏宽渐进加大。
 *
 * 与课程详情等内容页同一口径（600dp 起 20dp，每多 600dp 加 108dp），
 * 只取增量部分叠加到各元素原有的基础上，避免宽屏上卡片和按钮被拉得过散。
 */
@Composable
internal fun oobeHorizontalPadding(base: Dp): Dp {
    if (!isTabletWidth()) return base
    val extra = ((screenWidthDp() - 600).coerceIn(0, 600) / 600f * 108).dp
    return base + extra
}

/** 单页形态，决定正文布局。 */
private enum class OobeKind { Language, Basic, SignIn, Finish }

/** 引导中的一页。 */
private class OobeStep(
    /** `files/lottie` 下的素材名（不含扩展名）；空串表示无插图。 */
    val asset: String,
    val title: L10n,
    val desc: L10n?,
    val kind: OobeKind,
)

private val LanguageStep = OobeStep(
    "language",
    OnboardingStr.languageTitle,
    OnboardingStr.languageDesc,
    OobeKind.Language,
)

private val BasicStep = OobeStep(
    "basic_settings",
    OnboardingStr.basicTitle,
    OnboardingStr.basicDesc,
    OobeKind.Basic,
)

private val SignInStep = OobeStep(
    "",
    OnboardingStr.campusSignIn,
    null,
    OobeKind.SignIn,
)

private val FinishStep = OobeStep(
    "",
    OnboardingStr.brandName,
    OnboardingStr.finishDesc,
    OobeKind.Finish,
)

private val SetupSteps = listOf(BasicStep, SignInStep, FinishStep)

/**
 * 设置页自身的状态，与欢迎页、语言页互不影响。
 *
 * 开关初值直接读当前偏好，进引导时看到的就是实际生效值。
 */
internal class OobeSetupState {

    private val appPrefs = AppStorage.store(PREFS_APP)
    private val repository = CourseRepository.getInstance()

    var step by mutableIntStateOf(0)

    var weatherOn by mutableStateOf(appPrefs.getBoolean(KEY_TODAY_INFO_CARDS, true))
    var predictiveBackOn by mutableStateOf(
        appPrefs.getBoolean(PredictiveBackSettings.KEY_PREDICTIVE_BACK_ANIMATION, true)
    )
    var defaultHomepage by mutableStateOf(repository.getDefaultHomepage())
    var materialLevel by mutableStateOf(AppMaterialSettings.level)

    /** 默认首页立刻落盘：选择结果要在引导结束后仍然生效。 */
    fun selectDefaultHomepage(value: String) {
        defaultHomepage = value
        repository.setDefaultHomepage(value)
    }
}

/** 当前是否停在最后的「欢迎使用」页。 */
internal fun OobeSetupState.isFinishStep(): Boolean = step == SetupSteps.lastIndex

/**
 * 语言页：只有两张语言卡，选中即通知宿主。
 *
 * @param hidden 正在翻出去的那张卡，由翻转层重画，原位留白
 * @param onPick 选中回调，携带该卡在窗口中的矩形，供翻转层起翻
 * @param onRootPositioned 页面上报自身 root 坐标，翻转层据此把卡片矩形换算到本地坐标
 */
@Composable
internal fun OnboardingLanguageScreen(
    hidden: LanguagePref?,
    onBack: () -> Unit,
    onPick: (LanguagePref, Rect) -> Unit,
    onRootPositioned: (Offset) -> Unit,
    modifier: Modifier = Modifier,
) {
    // 卡片矩形只在点击时读一次，用普通 Map：写快照状态只会带来无意义的失效与开销
    val cardRects = remember { mutableMapOf<LanguagePref, Rect>() }
    val actionBarBackdrop = rememberLayerBackdrop()

    Column(
        modifier = modifier
            .fillMaxSize()
            .onGloballyPositioned { onRootPositioned(it.positionInRoot()) }
            .background(OobeBackgroundBrush)
            .windowInsetsPadding(WindowInsets.safeDrawing),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        OobeActionBar(showBack = true, backdrop = actionBarBackdrop, onBack = onBack)
        Box(Modifier.weight(1f).fillMaxWidth()) {
            StandardPage(LanguageStep, playLottie = true) {
                LanguageCard(
                    hidden = hidden,
                    onSelect = { pref -> cardRects[pref]?.let { onPick(pref, it) } },
                    onBounds = { pref, rect -> cardRects[pref] = rect },
                )
            }
        }
    }
}

/**
 * 设置页：基础设置 → 统一身份认证 → 完成页。
 * 页内切换沿用平板主 tab 的转场参数。
 * @param onFinishRequest 点击「开始使用」，退场动画由宿主统一处理
 * @param onReachedFinishPage 完成页入场结束后回调，宿主据此开始加载主界面
 * @param settled 形变是否已落定；落定前底部按钮不可点
 * @param playLottie 顶部插图是否可以开播：跟随形变进度提前放行，不必等整段动画落定
 * @param mainContentLoaded 主界面是否已加载完成，完成页的「开始使用」等它加载完才出现
 */
@Composable
internal fun OnboardingSetupScreen(
    state: OobeSetupState,
    onBack: () -> Unit,
    onFinishRequest: () -> Unit,
    onReachedFinishPage: () -> Unit = {},
    settled: Boolean = true,
    playLottie: Boolean = true,
    mainContentLoaded: Boolean = true,
    finishing: Boolean = false,
    modifier: Modifier = Modifier,
) {
    val steps = SetupSteps
    val lastStep = steps.lastIndex
    val stepIndex = state.step.coerceIn(0, lastStep)
    val current = steps[stepIndex]

    var shownStep by remember { mutableIntStateOf(stepIndex) }
    var fromStep by remember { mutableIntStateOf(-1) }
    var everSwitched by remember { mutableStateOf(false) }
    var setupOrigin by remember { mutableStateOf(Offset.Zero) }
    var setupSize by remember { mutableStateOf(IntSize.Zero) }
    var basicButtonBounds by remember { mutableStateOf<Rect?>(null) }
    var recoveringPassword by remember { mutableStateOf(false) }
    var showRecovery by remember { mutableStateOf(false) }
    val authReveal = remember { Animatable(1f) }
    LaunchedEffect(recoveringPassword) {
        if (showRecovery != recoveringPassword) {
            authReveal.animateTo(0f, tween(180, easing = FastOutSlowInEasing))
            showRecovery = recoveringPassword
        }
        if (authReveal.value < 1f) {
            authReveal.animateTo(1f, tween(300, easing = IonPortalEasing))
        }
    }
    val stepProgress = remember(shownStep) {
        Animatable(if (everSwitched) 0f else 1f)
    }
    LaunchedEffect(stepIndex) {
        if (stepIndex == shownStep) return@LaunchedEffect
        everSwitched = true
        fromStep = shownStep
        shownStep = stepIndex
    }
    val shown = steps[shownStep.coerceIn(0, lastStep)]
    val previousKind = steps.getOrNull(fromStep)?.kind
    val signInIncoming = shown.kind == OobeKind.SignIn
    val signInVisible = signInIncoming || previousKind == OobeKind.SignIn
    val signIn = if (signInVisible) rememberOobeSignInState() else null
    val recovery = if (recoveringPassword || showRecovery) rememberCampusPasswordRecoveryState() else null
    val account by CampusAccount.credentials.collectAsState()
    val focusManager = LocalFocusManager.current
    val keyboard = LocalSoftwareKeyboardController.current
    val signInFlip = (previousKind == OobeKind.Basic && signInIncoming) ||
        (previousKind == OobeKind.SignIn && shown.kind == OobeKind.Basic)
    val flipButton = basicButtonBounds?.takeIf { signInFlip && setupSize.width > 0 && setupSize.height > 0 }
    val flipProgress = { if (signInIncoming) stepProgress.value else 1f - stepProgress.value }
    LaunchedEffect(stepProgress) {
        stepProgress.animateTo(
            1f,
            tween(
                if (flipButton != null) OOBE_SIGN_IN_FLIP_MILLIS else TabletTabTransitionSpec.DURATION_MS,
                easing = FastOutSlowInEasing,
            ),
        )
        fromStep = -1
    }

    val finishIncoming = shown.kind == OobeKind.Finish
    val finishOutgoing = steps.getOrNull(fromStep)?.kind == OobeKind.Finish
    val showFinishBackdrop = finishIncoming || finishOutgoing
    val hasPrimaryButton = shown.kind == OobeKind.Basic || finishIncoming || flipButton != null

    val blurSupported = remember { isRenderEffectSupported() }

    // 完成页的按钮要等主界面加载完；其它页的按钮跟内容一起淡入，不必等形变落定
    // （contentAlpha 在形变 60% 就满，等落定会先亮着文字、再单独冒一个按钮出来）
    val buttonVisible = current.kind != OobeKind.Finish || mainContentLoaded
    val buttonAlpha by animateFloatAsState(
        targetValue = if (buttonVisible) 1f else 0f,
        animationSpec = tween(320),
        label = "oobePrimaryButtonAlpha",
    )

    // 完成页入场结束再通知宿主加载主界面，避免两套动画抢同一段帧
    LaunchedEffect(current.kind) {
        if (current.kind == OobeKind.Finish) {
            delay(FINISH_ANNOUNCE_DELAY_MILLIS.toLong().milliseconds)
            onReachedFinishPage()
        }
    }

    val authSwitching = recoveringPassword != showRecovery || authReveal.isRunning || authReveal.value < 1f
    val authEnabled = signInIncoming && settled && stepIndex == shownStep && fromStep == -1 && !authSwitching
    val canSubmitSignIn = authEnabled && !showRecovery && signIn != null &&
        !signIn.loading && (account != null || signIn.hasCredentials)
    val canSubmitRecovery = authEnabled && showRecovery && recovery != null &&
        when {
            recovery.isComplete -> true
            recovery.challenge != null -> recovery.canReset
            else -> recovery.canVerify
        }

    fun setRecoveryMode(show: Boolean) {
        focusManager.clearFocus()
        keyboard?.hide()
        recoveringPassword = show
    }

    fun submitRecovery() {
        if (!canSubmitRecovery || recovery == null) return
        focusManager.clearFocus()
        keyboard?.hide()
        when {
            recovery.isComplete -> {
                signIn?.password = ""
                setRecoveryMode(false)
            }
            recovery.challenge != null -> recovery.resetPassword()
            else -> recovery.verifySms()
        }
    }

    fun submitSignIn() {
        val form = signIn ?: return
        if (!canSubmitSignIn) return
        val signInStep = shownStep
        focusManager.clearFocus()
        keyboard?.hide()
        if (CampusAccount.credentials.value != null) {
            state.step = lastStep
        } else {
            form.signIn {
                if (state.step == signInStep) state.step = lastStep
            }
        }
    }

    fun goBack() {
        if (finishing || fromStep != -1) return
        focusManager.clearFocus()
        keyboard?.hide()
        when {
            recoveringPassword || showRecovery -> recoveringPassword = false
            stepIndex > 0 -> state.step = stepIndex - 1
            else -> onBack()
        }
    }

    NavigationBackHandlerFor(
        enabled = stepIndex > 0 || fromStep != -1,
        onBackCompleted = { goBack() },
        onBackCancelled = {},
    )
    // 下拉菜单的采样源：录下引导层自身（渐变底 + 卡片），弹窗按这层做玻璃
    val dropdownBackdrop = rememberLayerBackdrop()
    // 表单内的玻璃按钮只采样渐变底，避免在录制表单时回采自身。
    val authButtonBackdrop = rememberLayerBackdrop()
    // 页内开关、默认首页、材质档与深浅色都不经过动画，靠指纹补录那一帧即可
    val darkTheme = isAppDarkTheme()
    val dropdownRecordKey = remember(
        shownStep,
        fromStep,
        finishIncoming,
        darkTheme,
        state.weatherOn,
        state.predictiveBackOn,
        state.defaultHomepage,
        state.materialLevel,
    ) {
        listOf(
            shownStep,
            fromStep,
            finishIncoming,
            darkTheme,
            state.weatherOn,
            state.predictiveBackOn,
            state.defaultHomepage,
            state.materialLevel,
        )
    }
    // 切页动画在绘制期推进，按上一帧的进度判断变化即可在落定帧补录；
    // 完成页的流光与字标常驻逐帧，只有它需要一直录
    val dropdownMustRecord: () -> Boolean = remember(stepProgress, showFinishBackdrop) {
        var lastProgress = Float.NaN
        {
            val p = stepProgress.value
            val moved = p != lastProgress
            lastProgress = p
            showFinishBackdrop || moved
        }
    }

    // 透明 Scaffold 只为给基础设置里的下拉菜单提供本地弹窗宿主（引导层在应用根 Scaffold 之外）
    Scaffold(
        modifier = modifier.fillMaxSize(),
        containerColor = Color.Transparent,
        contentWindowInsets = WindowInsets(0, 0, 0, 0),
    ) { _ ->
        Box(Modifier.fillMaxSize().onGloballyPositioned {
            setupOrigin = it.positionInRoot()
            setupSize = it.size
        }) {
            // 整屏录一层：不透明的渐变底必须在层内，玻璃按钮才采得到东西。
            // 形变期间也挂采样层，否则顶栏返回键采不到背景、没有玻璃效果。
            Box(
                Modifier
                    .fillMaxSize()
                    .layerBackdrop(
                        dropdownBackdrop,
                        recordKey = dropdownRecordKey,
                        mustRecord = dropdownMustRecord,
                    ),
            ) {
                // 实色垫底：底部玻璃按钮采样的是这一层，整层透明会让它采到空气、
                // 渲染成一块没有内容的玻璃。所有页面都垫，完成页叠在上面的流光也才有底
                Box(Modifier.fillMaxSize().background(OobeBackgroundBase))

                // 普通步骤的底色；完成页把它让给流光，随切页进度淡出而不是硬切
                Box(
                    Modifier.fillMaxSize()
                        .then(if (signInVisible) Modifier.layerBackdrop(authButtonBackdrop) else Modifier)
                        .drawBehind {
                            val a = when {
                                finishIncoming -> 1f - stepProgress.value
                                finishOutgoing -> stepProgress.value
                                else -> 1f
                            }
                            if (a > 0.001f) drawRect(OobeBackgroundBrush, alpha = a)
                        },
                )

                // 光场和标志都留在采样层，完成页的玻璃按钮才能采到它们。
                if (showFinishBackdrop) {
                    val finishGlowState = remember {
                        HyperOSBackdropState().apply {
                            // 流光从稳定态开始，双环标志独立播放。
                            lightProgress = 1f
                            rippleProgress = 1f
                            rippleOpacity = 1f
                            waveProgress = 1.2f
                            waveOpacity = 0.8f
                            waveCenterY = 0.5f
                            logoOpacity = 1f
                            logoScale = 1f
                            logoYRef = 0f
                            buttonShadowAlpha = 0f
                            settingProgress = 0f
                        }
                    }
                    Box(
                        Modifier
                            .fillMaxSize()
                            .graphicsLayer {
                                alpha = if (finishIncoming) stepProgress.value else 1f - stepProgress.value
                            },
                    ) {
                        HyperOSWelcomeBackdrop(
                            state = finishGlowState,
                            modifier = Modifier.fillMaxSize(),
                            description = FinishStep.desc?.invoke(),
                            logoVisible = finishIncoming && !finishing,
                        )
                    }
                }

                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .windowInsetsPadding(WindowInsets.safeDrawing),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    Box(modifier = Modifier.weight(1f).fillMaxWidth()) {
                        for (index in listOf(fromStep, shownStep)) {
                            val page = steps.getOrNull(index) ?: continue
                            if (page.kind == OobeKind.SignIn) continue
                            key(page.kind) {
                                OobeStepPage(
                                    old = index == fromStep,
                                    progress = {
                                        if (flipButton != null && page.kind == OobeKind.Basic) {
                                            if (index == fromStep) 0f else 1f
                                        } else stepProgress.value
                                    },
                                    blurSupported = blurSupported,
                                ) {
                                    OobeStepContent(page, state, dropdownBackdrop, playLottie)
                                }
                            }
                        }
                    }

                    // 给悬浮在底部的按钮留出高度，避免遮住内容
                    if (hasPrimaryButton) Spacer(Modifier.height(50.dp + 38.dp))
                }

                if (flipButton != null) {
                    Box(Modifier.fillMaxSize().drawBehind {
                        drawRect(Color.Black.copy(alpha = MORPH_BACKGROUND_DIM * flipProgress()))
                    })
                }

                if (signInVisible && signIn != null) {
                    OobeSignInFlipPage(button = flipButton, progress = flipProgress) {
                        OobeStepPage(
                            old = !signInIncoming,
                            progress = {
                                if (flipButton == null) stepProgress.value else if (signInIncoming) 1f else 0f
                            },
                            blurSupported = blurSupported,
                        ) {
                            val authContent = Modifier.graphicsLayer {
                                alpha = authReveal.value
                                val blurPx = (1f - alpha) * 80f
                                renderEffect = if (blurSupported && blurPx > 0.5f) {
                                    BlurEffect(null, blurPx, blurPx, TileMode.Decal)
                                } else {
                                    null
                                }
                            }
                            StandardPage(
                                step = SignInStep,
                                playLottie = signInIncoming,
                                modifier = Modifier
                                    .windowInsetsPadding(WindowInsets.safeDrawing)
                                    .clipToBounds(),
                                headingText = when {
                                    !showRecovery -> SignInStep.title()
                                    recovery?.challenge != null && !recovery.isComplete -> CampusStr.newPassword()
                                    else -> CampusStr.passwordReset()
                                },
                                headingModifier = authContent,
                            ) {
                                Box(authContent.fillMaxWidth()) {
                                    if (showRecovery && recovery != null) {
                                        OnboardingRecoveryFields(recovery, authEnabled, ::submitRecovery)
                                    } else {
                                        OnboardingSignInFields(signIn, account, authEnabled, ::submitSignIn)
                                    }
                                }
                                val primaryText = when {
                                    showRecovery && recovery?.loading == true -> CommonStr.loading()
                                    showRecovery && recovery?.challenge == null -> CampusStr.verifySms()
                                    showRecovery -> CampusStr.confirm()
                                    signIn.loading -> CommonStr.loading()
                                    account != null -> OnboardingStr.next()
                                    else -> CampusStr.login()
                                }
                                OnboardingAuthActions(
                                    backdrop = authButtonBackdrop,
                                    primaryText = primaryText,
                                    primaryEnabled = if (showRecovery) canSubmitRecovery else canSubmitSignIn,
                                    onPrimary = if (showRecovery) ::submitRecovery else ::submitSignIn,
                                    secondaryText = when {
                                        showRecovery -> CampusStr.backToSignIn()
                                        account == null -> CampusStr.passwordReset()
                                        else -> null
                                    },
                                    secondaryEnabled = authEnabled && !signIn.loading,
                                    onSecondary = {
                                        if (!signIn.loading) setRecoveryMode(!showRecovery)
                                    },
                                )
                            }
                        }
                    }
                }
            }

            // 返回键与「继续」共用 dropdownBackdrop，且都置于录制层外，避免按钮入采样源形成循环采样。
            Box(
                Modifier
                    .align(Alignment.TopCenter)
                    .fillMaxWidth()
                    .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top)),
            ) {
                OobeActionBar(
                    showBack = current.kind != OobeKind.Finish,
                    backdrop = dropdownBackdrop,
                    onBack = { goBack() },
                )
            }

            if (hasPrimaryButton) {
                OobePrimaryButton(
                    text = if (current.kind == OobeKind.Finish) {
                        OnboardingStr.start()
                    } else {
                        OnboardingStr.next()
                    },
                    backdrop = dropdownBackdrop,
                    // 按钮随内容淡入，形变落定后才响应点击。
                    enabled = settled && buttonVisible && !finishing && fromStep == -1 && stepIndex == shownStep,
                    fillColor = if (current.kind == OobeKind.Finish) Color.White else null,
                    textColor = if (current.kind == OobeKind.Finish) Color(0xFF000000) else null,
                    modifier = Modifier
                        .align(Alignment.BottomCenter)
                        .graphicsLayer {
                            alpha = buttonAlpha
                            translationY = (1f - buttonAlpha) * 10.dp.toPx()
                        },
                    surfaceModifier = when {
                        flipButton != null -> Modifier.oobeSignInFlipButton(flipButton, setupSize, flipProgress)
                        current.kind == OobeKind.Basic -> Modifier.onGloballyPositioned {
                            basicButtonBounds = it.boundsInRoot().translate(-setupOrigin)
                                .takeIf { bounds -> bounds.width > 0f && bounds.height > 0f }
                        }
                        else -> Modifier
                    },
                    onClick = {
                        if (current.kind == OobeKind.Finish) {
                            onFinishRequest()
                        } else {
                            state.step = (stepIndex + 1).coerceAtMost(lastStep)
                        }
                    },
                )
            }

        }
    }
}

/** 完成页入场到「通知宿主加载主界面」之间的等待（毫秒）。 */
private const val FINISH_ANNOUNCE_DELAY_MILLIS = 420

/** 切页中的一页：与平板端主 tab 转场同参数（旧页缩到 0.98、模糊升起、淡出）。 */
@Composable
private fun OobeStepPage(
    old: Boolean,
    progress: () -> Float,
    blurSupported: Boolean,
    content: @Composable () -> Unit,
) {
    Box(
        modifier = Modifier
            .fillMaxSize()
            // 新页压在旧页之上，交叉时不被旧页盖住
            .zIndex(if (old) 0f else 1f)
            .graphicsLayer {
                val p = progress()
                val min = TabletTabTransitionSpec.SCALE_MIN
                alpha = if (old) 1f - p else p
                val scale = if (old) 1f + (min - 1f) * p else min + (1f - min) * p
                scaleX = scale
                scaleY = scale
                val blurDp = TabletTabTransitionSpec.MAX_BLUR_DP * if (old) p else (1f - p)
                renderEffect = if (blurSupported && blurDp > 0.01f) {
                    val blurPx = blurDp.dp.toPx()
                    BlurEffect(null, blurPx, blurPx, TileMode.Clamp)
                } else {
                    null
                }
            },
    ) {
        content()
    }
}

/** 设置页里单页的正文。 */
@Composable
private fun OobeStepContent(
    page: OobeStep,
    state: OobeSetupState,
    backdrop: GlassBackdrop,
    playLottie: Boolean,
) {
    when (page.kind) {
        OobeKind.Basic -> StandardPage(
            page,
            playLottie = playLottie,
            content = { BasicSettingsCard(state, backdrop) },
        )

        OobeKind.Finish -> Unit

        OobeKind.Language, OobeKind.SignIn -> Unit
    }
}

/**
 * 基础设置卡片：天气、预测性返回、默认首页、应用材质。
 *
 * 所有开关立即写盘——引导里改的就是真实偏好，不是草稿。
 */
@Composable
private fun BasicSettingsCard(
    state: OobeSetupState,
    backdrop: GlassBackdrop,
) {
    val appPrefs = remember { AppStorage.store(PREFS_APP) }
    // 与设置页同一套：容器透明，玻璃底交给采样层
    val glassDropdownColors = DropdownDefaults.dropdownColors(
        containerColor = Color.Transparent,
        selectedContainerColor = Color.Transparent,
    )

    Card(modifier = Modifier.fillMaxWidth()) {
        SwitchPreference(
            title = PreferenceStr.showWeather(),
            summary = PreferenceStr.showWeatherSummary(),
            checked = state.weatherOn,
            onCheckedChange = {
                state.weatherOn = it
                appPrefs.edit { putBoolean(KEY_TODAY_INFO_CARDS, it) }
            },
        )
        SwitchPreference(
            title = PreferenceStr.predictiveBack(),
            summary = PreferenceStr.predictiveBackSummary(),
            checked = state.predictiveBackOn,
            onCheckedChange = {
                state.predictiveBackOn = it
                PredictiveBackSettings.enabled = it
                appPrefs.edit {
                    putBoolean(PredictiveBackSettings.KEY_PREDICTIVE_BACK_ANIMATION, it)
                }
            },
        )
        OverlayDropdownMenu(
            title = PreferenceStr.defaultHomepage(),
            summary = PreferenceStr.defaultHomepageSummary(),
            entry = DropdownEntry(
                items = listOf(
                    DropdownItem(
                        text = CommonStr.today(),
                        selected = state.defaultHomepage == HOMEPAGE_TODAY,
                        onClick = { state.selectDefaultHomepage(HOMEPAGE_TODAY) },
                    ),
                    DropdownItem(
                        text = PreferenceStr.schedule(),
                        selected = state.defaultHomepage == HOMEPAGE_SCHEDULE,
                        onClick = { state.selectDefaultHomepage(HOMEPAGE_SCHEDULE) },
                    ),
                )
            ),
            collapseOnSelection = true,
            renderInRootScaffold = false,
            liquidGlassBackdrop = backdrop,
            dropdownColors = glassDropdownColors,
        )
        OverlayDropdownMenu(
            title = PreferenceStr.appMaterialEffect(),
            entry = DropdownEntry(
                items = AppMaterialSettings.entries.map { (value, label) ->
                    DropdownItem(
                        text = label,
                        selected = state.materialLevel == value,
                        onClick = {
                            AppMaterialSettings.apply(value)
                            state.materialLevel = AppMaterialSettings.level
                            appPrefs.edit {
                                putString(AppMaterialSettings.KEY_APP_MATERIAL, state.materialLevel)
                            }
                        },
                    )
                }
            ),
            // 平台锁定档位或本机不具备完整玻璃能力（Android < 33）时不给切换入口
            enabled = AppMaterialSettings.isMaterialSelectable(),
            collapseOnSelection = true,
            renderInRootScaffold = false,
            liquidGlassBackdrop = backdrop,
            dropdownColors = glassDropdownColors,
        )
    }
}

/** 顶栏：与设置语言页同一颗液态玻璃返回键，56dp 高、左侧 16dp。 */
@Composable
private fun OobeActionBar(
    showBack: Boolean,
    backdrop: GlassBackdrop,
    onBack: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(56.dp)
            .padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (showBack) {
            // 引导阶段固定浅色，跟语言页返回键保持一致
            CompositionLocalProvider(LocalForcedDarkTheme provides false) {
                AppNexioTheme(colors = rememberAppThemeColors(isDark = false, monetEnabled = false)) {
                    IconButton(
                        onClick = onBack,
                        backdrop = backdrop,
                        icon = NexioIcons.ChevronBackward,
                        contentDescription = OnboardingStr.back(),
                        iconSize = 24.dp,
                        iconOffset = DpOffset(x = (-2).dp, y = 0.dp),
                        iconTint = Color(0xE6000000),
                        performHapticFeedback = false,
                    )
                }
            }
        }
    }
}

/** 底部按钮：复用应用的玻璃文字按钮，左右 28dp（与设置语言页一致）、距底 38dp。 */
@Composable
private fun OobePrimaryButton(
    text: String,
    backdrop: GlassBackdrop,
    enabled: Boolean,
    modifier: Modifier = Modifier,
    primary: Boolean = true,
    fillColor: Color? = null,
    textColor: Color? = null,
    surfaceModifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    TextButton(
        text = text,
        enabled = enabled,
        backdrop = backdrop,
        primary = primary,
        fillColor = fillColor,
        textColor = textColor,
        minHeight = 50.dp,
        onClick = onClick,
        modifier = modifier
            .fillMaxWidth()
            .navigationBarsPadding()
            .padding(horizontal = 28.dp)
            .padding(bottom = 38.dp)
            .then(surfaceModifier),
    )
}

/** 普通页骨架：62dp 留白 → 70dp 插图 → 标题块 → 内容区。 */
@Composable
private fun StandardPage(
    step: OobeStep,
    playLottie: Boolean,
    modifier: Modifier = Modifier,
    headingText: String = step.title(),
    headingModifier: Modifier = Modifier,
    content: @Composable () -> Unit,
) {
    Column(
        modifier = modifier.fillMaxSize().verticalScroll(rememberScrollState()),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        // 与设置语言页对齐的起点留白；此 Column 在 safeDrawing 内，状态栏与顶栏高度已扣除，故为 62dp。
        Spacer(Modifier.height(62.dp))
        // 固定占位：Lottie 异步解析，解析完前什么都不画；让它自己撑开会让整页跳一下
        Box(Modifier.size(70.dp)) {
            if (step.kind == OobeKind.SignIn) {
                Image(
                    painter = rememberOnboardingLineArt(Res.drawable.oobe_sign_in, playLottie),
                    contentDescription = null,
                    modifier = Modifier.fillMaxSize(),
                )

            } else if (step.asset.isNotEmpty()) {
                // 页面露脸前不开播：形变浮层组合更早，从首帧播会在展开结束时停在末帧（常为空）。
                HyperLottie(
                    asset = step.asset,
                    modifier = Modifier.fillMaxSize(),
                    active = playLottie,
                )
            }
        }
        Spacer(Modifier.height(10.dp))
        if (step.kind == OobeKind.SignIn) {
            OnboardingSignInMetadata()
            Spacer(Modifier.height(18.dp))
        }

        Column(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = if (step.kind == OobeKind.SignIn) 62.dp else 96.dp)
                .padding(horizontal = 12.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            if (step.kind == OobeKind.Language) {
                CyclingHeading(step)
            } else {
                Text(
                    text = headingText,
                    modifier = headingModifier.semantics { heading() },
                    fontSize = 32.sp,
                    lineHeight = 42.sp,
                    fontWeight = FontWeight.Medium,
                    fontFamily = FontFamily.SansSerif,
                    textAlign = TextAlign.Center,
                    color = Color(0xE6000000),
                )
                step.desc?.let { desc ->
                    Spacer(Modifier.height(6.dp))
                    Text(
                        text = desc(),
                        modifier = Modifier.padding(horizontal = 16.dp),
                        fontSize = 14.sp,
                        lineHeight = 20.sp,
                        textAlign = TextAlign.Center,
                        color = SummaryColor,
                    )
                }
            }
        }

        Column(
            modifier = Modifier
                .fillMaxWidth()
                // 语言页列表左右 28dp，内容区沿用同一口径
                .padding(horizontal = 28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Spacer(Modifier.height(20.dp))
            content()
            Spacer(Modifier.height(24.dp))
        }
    }
}

/**
 * 语言页标题：中英文轮播。
 *
 * 先淡出、隐藏后再换语言、再淡入，两行不重叠。这里不走 [L10n.invoke]（那只按当前
 * 应用语言取一条），而是用 raw() 取原文，同一屏就能先显示中文再切到英文。
 */
@Composable
private fun CyclingHeading(step: OobeStep) {
    var showZh by remember { mutableStateOf(true) }
    var visible by remember { mutableStateOf(true) }
    LaunchedEffect(Unit) {
        while (true) {
            delay(HEADING_HOLD_MILLIS.toLong().milliseconds)
            visible = false
            delay(HEADING_FADE_OUT_MILLIS.toLong().milliseconds)
            showZh = !showZh
            visible = true
            delay(HEADING_FADE_IN_MILLIS.toLong().milliseconds)
        }
    }
    val alpha by animateFloatAsState(
        targetValue = if (visible) 1f else 0f,
        animationSpec = tween(
            if (visible) HEADING_FADE_IN_MILLIS else HEADING_FADE_OUT_MILLIS,
        ),
        label = "oobeLanguageHeading",
    )
    // 中英两行宽度不同：撑满宽度并居中，切换时锚点在中心
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .graphicsLayer { this.alpha = alpha },
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(
            text = step.title.raw(showZh),
            fontSize = 32.sp,
            lineHeight = 42.sp,
            fontWeight = FontWeight.Medium,
            textAlign = TextAlign.Center,
            color = TitleColor,
        )
        step.desc?.let { desc ->
            Spacer(Modifier.height(6.dp))
            Text(
                text = desc.raw(showZh),
                fontSize = 14.sp,
                lineHeight = 20.sp,
                textAlign = TextAlign.Center,
                color = SummaryColor,
            )
        }
    }
}

/** 语言标题轮播：每段停留时长与淡出/淡入时长（毫秒）。 */
private const val HEADING_HOLD_MILLIS = 3200
private const val HEADING_FADE_OUT_MILLIS = 240
private const val HEADING_FADE_IN_MILLIS = 420

/** 最小 60dp 的卡片行：17sp 文案 + 可选副标题 + 右侧控件。 */
@Composable
private fun OobeRow(
    label: String,
    subtitle: String? = null,
    trailing: @Composable (() -> Unit)? = null,
    onClick: (() -> Unit)? = null,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 60.dp)
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier)
            .padding(horizontal = 18.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Text(text = label, fontSize = 17.sp, color = TitleColor)
            if (subtitle != null) {
                Spacer(Modifier.height(2.dp))
                Text(text = subtitle, fontSize = 14.sp, color = SummaryColor)
            }
        }
        trailing?.invoke()
    }
}

@Composable
private fun LanguageCard(
    hidden: LanguagePref?,
    onSelect: (LanguagePref) -> Unit,
    onBounds: (LanguagePref, Rect) -> Unit,
) {
    // 每种语言一张独立卡片，语言页没有选中态
    Column(
        modifier = Modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        LanguageCardItem(LanguagePref.ZH, OnboardingStr.chinese, hidden, onSelect, onBounds)
        LanguageCardItem(LanguagePref.ZH_TW, OnboardingStr.chineseTraditionalTw, hidden, onSelect, onBounds)
        LanguageCardItem(LanguagePref.ZH_HK, OnboardingStr.chineseTraditionalHk, hidden, onSelect, onBounds)
        LanguageCardItem(LanguagePref.JA, OnboardingStr.japanese, hidden, onSelect, onBounds)
        LanguageCardItem(LanguagePref.EN, OnboardingStr.english, hidden, onSelect, onBounds)
    }
}

@Composable
private fun LanguageCardItem(
    pref: LanguagePref,
    label: L10n,
    hidden: LanguagePref?,
    onSelect: (LanguagePref) -> Unit,
    onBounds: (LanguagePref, Rect) -> Unit,
) {
    Card(
        modifier = Modifier
            // 翻转层要按这张卡的真实矩形起翻
            .onGloballyPositioned { onBounds(pref, it.boundsInRoot()) }
            // 正在翻出去的那张由翻转层重画，原位留白，免得同时看到两张
            .graphicsLayer { alpha = if (hidden == pref) 0f else 1f },
    ) {
        OobeRow(label = label(), onClick = { onSelect(pref) }, trailing = {})
    }
}

/** 写入语言设置：全局语言 + 持久化一次完成。 */
internal fun selectLanguage(pref: LanguagePref) {
    AppLanguage.set(pref)
    LanguageStore.save(pref)
}
