package com.haooz.chedule.ui.activities.oobe

import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withLink
import androidx.compose.ui.unit.dp
import com.haooz.chedule.data.platform.AppInfo
import com.haooz.chedule.data.platform.CampusAccount
import com.haooz.chedule.data.platform.CampusCredentials
import com.haooz.chedule.data.platform.CampusField
import com.haooz.chedule.i18n.CampusStr
import com.haooz.chedule.i18n.OnboardingStr
import com.haooz.chedule.ui.activities.campus.CampusNewPasswordFields
import com.haooz.chedule.ui.activities.campus.CampusPasswordRecoveryState
import com.haooz.chedule.ui.activities.campus.CampusQuery
import com.haooz.chedule.ui.activities.campus.campusError
import com.haooz.chedule.ui.activities.campus.rememberCampusQuery
import com.haooz.nexioui.button.ButtonDefaults
import com.haooz.nexioui.button.FlatIconButton
import com.haooz.nexioui.button.FlatTextButton
import com.haooz.nexioui.icon.NexioIcons
import com.haooz.nexioui.icon.extended.Contacts
import com.haooz.nexioui.icon.extended.Hide
import com.haooz.nexioui.icon.extended.Lock
import com.haooz.nexioui.icon.extended.Show
import com.haooz.nexioui.text.NexioText
import com.haooz.nexioui.textfield.FormTextField
import com.haooz.nexioui.textbutton.TextButton
import com.haooz.nexioui.theme.NexioTheme
import com.haooz.softglass.backdrop.GlassBackdrop

@Stable
internal class OobeSignInState(private val login: CampusQuery<Unit>) {
    var studentId by mutableStateOf("")
    var password by mutableStateOf("")
    val loading get() = login.loading
    val error get() = login.error
    val hasCredentials get() = studentId.isNotBlank() && password.isNotEmpty()

    fun signIn(onSuccess: () -> Unit) {
        if (loading || !hasCredentials) return
        login.run {
            CampusAccount.signIn(studentId, password)
            password = ""
            onSuccess()
        }
    }
}

@Composable
internal fun rememberOobeSignInState(): OobeSignInState {
    val login = rememberCampusQuery<Unit>()
    return remember(login) { OobeSignInState(login) }
}

@Composable
internal fun OnboardingSignInFields(
    state: OobeSignInState,
    account: CampusCredentials?,
    enabled: Boolean,
    onSubmit: () -> Unit,
) {
    val formEnabled = enabled && !state.loading
    var passwordVisible by remember { mutableStateOf(false) }
    val windowFocused = LocalWindowInfo.current.isWindowFocused
    LaunchedEffect(formEnabled, windowFocused) {
        if (!formEnabled || !windowFocused) passwordVisible = false
    }

    Column(
        Modifier.fillMaxWidth(),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        if (account == null) {
            val studentIdLabel = CampusStr.username()
            val passwordLabel = CampusStr.password()
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                NexioText(studentIdLabel, style = NexioTheme.textStyles.headline2)
                FormTextField(
                    value = state.studentId,
                    onValueChange = { state.studentId = it.trim().take(4096) },
                    label = studentIdLabel,
                    placeholder = CampusStr.studentIdPlaceholder(),
                    keyboardOptions = KeyboardOptions(
                        keyboardType = KeyboardType.Number,
                        imeAction = ImeAction.Next,
                        autoCorrectEnabled = false,
                    ),
                    enabled = formEnabled,
                    modifier = Modifier.fillMaxWidth(),
                    leadingIcon = { SignInFieldIcon(NexioIcons.Contacts) },
                )
            }
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                NexioText(passwordLabel, style = NexioTheme.textStyles.headline2)
                FormTextField(
                    value = state.password,
                    onValueChange = {
                        if (it.length <= 4096 && '\n' !in it && '\r' !in it) state.password = it
                    },
                    label = passwordLabel,
                    placeholder = CampusStr.passwordPlaceholder(),
                    keyboardOptions = KeyboardOptions(
                        keyboardType = KeyboardType.Password,
                        imeAction = ImeAction.Done,
                        autoCorrectEnabled = false,
                    ),
                    keyboardActions = KeyboardActions(onDone = { onSubmit() }),
                    enabled = formEnabled,
                    modifier = Modifier.fillMaxWidth(),
                    visualTransformation = if (passwordVisible) VisualTransformation.None else PasswordVisualTransformation(),
                    leadingIcon = { SignInFieldIcon(NexioIcons.Lock) },
                    trailingIcon = {
                        FlatIconButton(
                            onClick = { passwordVisible = !passwordVisible },
                            enabled = formEnabled,
                            modifier = Modifier.padding(end = 4.dp),
                            minWidth = 48.dp,
                            minHeight = 48.dp,
                        ) {
                            Image(
                                imageVector = if (passwordVisible) NexioIcons.Show else NexioIcons.Hide,
                                contentDescription = if (passwordVisible) CampusStr.hidePassword() else CampusStr.showPassword(),
                                modifier = Modifier.size(22.dp),
                                colorFilter = ColorFilter.tint(NexioTheme.colorScheme.primary),
                            )
                        }
                    },
                )
            }
        } else {
            NexioText(account.studentId, style = NexioTheme.textStyles.body1)
        }
        state.error?.let {
            NexioText(campusError(it), color = NexioTheme.colorScheme.error, style = NexioTheme.textStyles.body2)
        }
    }
}

@Composable
internal fun OnboardingRecoveryFields(
    recovery: CampusPasswordRecoveryState,
    enabled: Boolean,
    onVerify: () -> Unit,
) {
    val editable = enabled && !recovery.loading
    Column(
        Modifier.fillMaxWidth(),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        when {
            recovery.isComplete -> NexioText(CampusStr.completed(), style = NexioTheme.textStyles.body1)
            recovery.challenge != null -> CampusNewPasswordFields(recovery, editable)
            else -> {
                val phoneLabel = CampusStr.field(CampusField.Phone)
                val codeLabel = CampusStr.verificationCode()
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    NexioText(phoneLabel, style = NexioTheme.textStyles.headline2)
                    FormTextField(
                        value = recovery.phone,
                        onValueChange = { recovery.phone = it.filter(Char::isDigit).take(11) },
                        label = phoneLabel,
                        placeholder = CampusStr.phonePlaceholder(),
                        keyboardOptions = KeyboardOptions(
                            keyboardType = KeyboardType.Phone,
                            imeAction = ImeAction.Next,
                        ),
                        enabled = editable && !recovery.smsSent,
                        modifier = Modifier.fillMaxWidth(),
                        leadingIcon = { SignInFieldIcon(NexioIcons.Contacts) },
                    )
                }
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    NexioText(codeLabel, style = NexioTheme.textStyles.headline2)
                    FormTextField(
                        value = recovery.code,
                        onValueChange = { recovery.code = it.filter(Char::isDigit).take(12) },
                        label = codeLabel,
                        placeholder = CampusStr.verificationCodePlaceholder(),
                        keyboardOptions = KeyboardOptions(
                            keyboardType = KeyboardType.Number,
                            imeAction = ImeAction.Done,
                        ),
                        keyboardActions = KeyboardActions(onDone = { onVerify() }),
                        enabled = editable,
                        modifier = Modifier.fillMaxWidth(),
                        leadingIcon = { SignInFieldIcon(NexioIcons.Lock) },
                        trailingIcon = {
                            AuthTextAction(
                                text = CampusStr.sendSms(),
                                onClick = recovery::sendSms,
                                enabled = enabled && recovery.canSendSms,
                                textStyle = NexioTheme.textStyles.body2,
                                modifier = Modifier.padding(end = 4.dp),
                                insideMargin = PaddingValues(horizontal = 8.dp),
                            )
                        },
                    )
                }
            }
        }
        recovery.error?.let {
            NexioText(campusError(it), color = NexioTheme.colorScheme.error, style = NexioTheme.textStyles.body2)
        }
    }
}

@Composable
internal fun OnboardingAuthActions(
    backdrop: GlassBackdrop,
    primaryText: String,
    primaryEnabled: Boolean,
    onPrimary: () -> Unit,
    secondaryText: String?,
    secondaryEnabled: Boolean,
    onSecondary: () -> Unit,
) {
    Row(
        Modifier.fillMaxWidth().padding(top = 20.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        TextButton(
            text = primaryText,
            onClick = onPrimary,
            backdrop = backdrop,
            enabled = primaryEnabled,
            modifier = Modifier.weight(1f),
            minHeight = 50.dp,
        )
        if (secondaryText != null) {
            AuthTextAction(
                text = secondaryText,
                onClick = onSecondary,
                enabled = secondaryEnabled,
                modifier = Modifier.weight(1f),
            )
        }
    }
}

@Composable
private fun AuthTextAction(
    text: String,
    onClick: () -> Unit,
    enabled: Boolean,
    modifier: Modifier = Modifier,
    textStyle: TextStyle = NexioTheme.textStyles.button,
    insideMargin: PaddingValues = PaddingValues(horizontal = 12.dp),
) {
    FlatTextButton(
        text = text,
        onClick = onClick,
        enabled = enabled,
        modifier = modifier,
        minHeight = 48.dp,
        insideMargin = insideMargin,
        textStyle = textStyle,
        colors = ButtonDefaults.textButtonColors(
            disabledColor = Color.Transparent,
            textColor = NexioTheme.colorScheme.primary,
            alpha = 0f,
        ),
    )
}

@Composable
private fun SignInFieldIcon(icon: ImageVector) {
    Image(
        imageVector = icon,
        contentDescription = null,
        modifier = Modifier.padding(start = 16.dp).size(22.dp),
        colorFilter = ColorFilter.tint(NexioTheme.colorScheme.onSurface.copy(alpha = 0.60f)),
    )
}

@Composable
internal fun OnboardingSignInMetadata() {
    val color = NexioTheme.colorScheme.onSurface.copy(alpha = 0.65f)
    val repoLink = remember(color) {
        buildAnnotatedString {
            withLink(
                LinkAnnotation.Url(
                    url = "https://github.com/lose2me/xzitpocket",
                    styles = TextLinkStyles(style = SpanStyle(color = color)),
                ),
            ) {
                append("github.com/lose2me/xzitpocket")
            }
        }
    }
    Column(
        modifier = Modifier.fillMaxWidth().padding(horizontal = 28.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        NexioText(repoLink, style = NexioTheme.textStyles.body2, textAlign = TextAlign.Center)
        NexioText(
            OnboardingStr.projectVersion(AppInfo.version),
            style = NexioTheme.textStyles.body2,
            color = color,
            textAlign = TextAlign.Center,
        )
    }
}
