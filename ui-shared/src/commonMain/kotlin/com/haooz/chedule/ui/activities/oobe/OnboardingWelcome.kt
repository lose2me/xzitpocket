package com.haooz.chedule.ui.activities.oobe

import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withLink
import androidx.compose.ui.unit.dp
import com.haooz.chedule.data.platform.CampusAccount
import com.haooz.chedule.data.platform.PrivacyConsent
import com.haooz.chedule.i18n.CampusStr
import com.haooz.chedule.i18n.ChromeStr
import com.haooz.chedule.i18n.MiscStr
import com.haooz.chedule.i18n.OnboardingStr
import com.haooz.chedule.ui.activities.PrivacyPolicyScreen
import com.haooz.chedule.ui.activities.campus.CampusSignInFields
import com.haooz.chedule.ui.activities.campus.campusError
import com.haooz.chedule.ui.activities.campus.rememberCampusQuery
import com.haooz.chedule.ui.components.DocumentPageScaffold
import com.haooz.nexioui.button.Button
import com.haooz.nexioui.button.ButtonDefaults
import com.haooz.nexioui.button.FlatTextButton
import com.haooz.nexioui.checkbox.Checkbox
import com.haooz.nexioui.navigationback.NavigationBackHandlerFor
import com.haooz.nexioui.progressindicator.CircularProgressIndicator
import com.haooz.nexioui.text.NexioText
import com.haooz.nexioui.theme.NexioTheme

@Composable
internal fun OnboardingWelcome(
    onContinue: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    val account by CampusAccount.credentials.collectAsState()
    val consented by PrivacyConsent.consented.collectAsState()
    val login = rememberCampusQuery<Unit>()
    var studentId by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var agreed by remember { mutableStateOf(false) }
    var showingPolicy by remember { mutableStateOf(false) }
    val focusManager = LocalFocusManager.current
    val keyboard = LocalSoftwareKeyboardController.current
    val canContinue = enabled && !login.loading && !showingPolicy && (agreed || consented)

    fun dismissKeyboard() {
        focusManager.clearFocus()
        keyboard?.hide()
    }

    fun continueWithConsent() {
        dismissKeyboard()
        if (!consented) PrivacyConsent.setConsented()
    }

    NavigationBackHandlerFor(
        enabled = showingPolicy,
        onBackCompleted = { showingPolicy = false },
        onBackCancelled = {},
    )

    Box(modifier) {
        Column(
            Modifier
                .fillMaxSize()
                .windowInsetsPadding(WindowInsets.safeDrawing)
                .imePadding()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 24.dp, vertical = 28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(24.dp, Alignment.CenterVertically),
        ) {
            OobeBrand(logoSize = 100.dp, animateLogo = true)
            Column(
                Modifier.widthIn(max = 420.dp).fillMaxWidth(),
                verticalArrangement = Arrangement.spacedBy(12.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                NexioText(OnboardingStr.campusSignIn(), style = NexioTheme.textStyles.title4)
                val signedIn = account
                if (signedIn == null) {
                    CampusSignInFields(
                        studentId = studentId,
                        onStudentIdChange = { studentId = it },
                        password = password,
                        onPasswordChange = { password = it },
                        enabled = enabled && !login.loading && !showingPolicy,
                    )
                } else {
                    NexioText(signedIn.studentId, style = NexioTheme.textStyles.body1)
                }
                if (!consented) {
                    WelcomeConsent(
                        agreed = agreed,
                        enabled = enabled && !showingPolicy,
                        onCheckedChange = { agreed = it },
                        onOpenPolicy = {
                            dismissKeyboard()
                            showingPolicy = true
                        },
                    )
                }
                login.error?.let {
                    NexioText(campusError(it), color = NexioTheme.colorScheme.error, style = NexioTheme.textStyles.body2)
                }
                Button(
                    modifier = Modifier.fillMaxWidth(),
                    enabled = canContinue && (signedIn != null || studentId.isNotBlank() && password.isNotEmpty()),
                    colors = ButtonDefaults.buttonColorsPrimary(),
                    onClick = {
                        continueWithConsent()
                        if (signedIn != null) {
                            onContinue()
                        } else {
                            login.run {
                                CampusAccount.signIn(studentId, password)
                                password = ""
                                onContinue()
                            }
                        }
                    },
                ) {
                    if (login.loading) {
                        CircularProgressIndicator(size = 20.dp)
                    } else {
                        NexioText(
                            text = if (signedIn == null) CampusStr.login() else OnboardingStr.next(),
                            style = NexioTheme.textStyles.button,
                        )
                    }
                }
                if (signedIn == null) {
                    FlatTextButton(
                        text = OnboardingStr.skipSignIn(),
                        enabled = canContinue,
                        onClick = {
                            continueWithConsent()
                            password = ""
                            onContinue()
                        },
                    )
                }
            }
        }
        if (showingPolicy) {
            Box(
                Modifier.fillMaxSize().background(Color.White).pointerInput(Unit) {
                    awaitEachGesture { awaitFirstDown(requireUnconsumed = false) }
                },
            ) {
                DocumentPageScaffold(
                    title = ChromeStr.privacyPolicy(),
                    onBack = { showingPolicy = false },
                ) { scrollBehavior, _ ->
                    PrivacyPolicyScreen(scrollBehavior = scrollBehavior)
                }
            }
        }
    }
}

@Composable
private fun WelcomeConsent(
    agreed: Boolean,
    enabled: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    onOpenPolicy: () -> Unit,
) {
    val policy = MiscStr.privacyPolicyLink()
    val agreement = OnboardingStr.agreeTerms()
    val accent = NexioTheme.colorScheme.primary
    val label = buildAnnotatedString {
        append(agreement.substringBefore("%s"))
        withLink(
            LinkAnnotation.Clickable(
                tag = "privacyPolicy",
                styles = TextLinkStyles(SpanStyle(color = accent, textDecoration = TextDecoration.Underline)),
                linkInteractionListener = { if (enabled) onOpenPolicy() },
            ),
        ) {
            append(policy)
        }
        append(agreement.substringAfter("%s"))
    }
    Row(
        Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Checkbox(
            state = if (agreed) ToggleableState.On else ToggleableState.Off,
            onClick = { onCheckedChange(!agreed) },
            enabled = enabled,
            modifier = Modifier.semantics { contentDescription = label.text },
        )
        NexioText(label, modifier = Modifier.weight(1f), style = NexioTheme.textStyles.body2)
    }
}
