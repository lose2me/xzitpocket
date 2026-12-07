package com.haooz.nexioui.textfield

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.isSpecified
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.haooz.nexioui.text.NexioText
import com.haooz.nexioui.theme.NexioTheme
import com.haooz.softglass.shape.continuousBackground
import com.haooz.softglass.shape.continuousBorder

/** 单行表单输入。输入层随 Compose 动画绘制，并支持键盘动作和密码掩码。 */
@Composable
fun FormTextField(
    value: String,
    onValueChange: (String) -> Unit,
    label: String,
    placeholder: String,
    keyboardOptions: KeyboardOptions,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    keyboardActions: KeyboardActions = KeyboardActions.Default,
    visualTransformation: VisualTransformation = VisualTransformation.None,
    leadingIcon: @Composable (() -> Unit)? = null,
    trailingIcon: @Composable (() -> Unit)? = null,
) {
    var focused by remember { mutableStateOf(false) }
    val colors = NexioTheme.colorScheme
    val style = NexioTheme.textStyles.main.copy(color = colors.onSurface, fontWeight = FontWeight.Medium)
    BasicTextField(
        value = value,
        onValueChange = onValueChange,
        modifier = modifier
            .onFocusChanged { focused = it.isFocused }
            .semantics { contentDescription = label },
        enabled = enabled,
        singleLine = true,
        textStyle = style,
        cursorBrush = SolidColor(colors.primary),
        keyboardOptions = keyboardOptions,
        keyboardActions = keyboardActions,
        visualTransformation = visualTransformation,
        decorationBox = { input ->
            TextFieldShell(
                text = value,
                modifier = Modifier,
                insideMargin = DpSize(12.dp, 16.dp),
                cornerRadius = 20.dp,
                label = placeholder,
                useLabelAsPlaceholder = true,
                enabled = enabled,
                isFocused = enabled && focused,
                leadingIcon = leadingIcon,
                trailingIcon = trailingIcon,
                containerColor = if (NexioTheme.isDark) colors.surface else Color.White,
                idleBorderColor = colors.primary.copy(alpha = 0.18f),
            ) {
                Box {
                    if (value.isEmpty()) {
                        NexioText(
                            placeholder,
                            style = style.copy(color = colors.onSurface.copy(alpha = 0.60f)),
                        )
                    }
                    input()
                }
            }
        },
    )
}

internal enum class LabelAnimState { Hidden, Placeholder, Normal, Floating }

/**
 * 共享外壳：连续圆角背景 + 聚焦主色描边动画 + 浮动标签 + 前后图标。
 * 由调用方提供输入区，使需要自定义键盘或掩码的字段也能使用同一外壳。
 */
@Composable
internal fun TextFieldShell(
    text: String,
    modifier: Modifier,
    insideMargin: DpSize,
    cornerRadius: Dp,
    label: String,
    useLabelAsPlaceholder: Boolean,
    enabled: Boolean,
    isFocused: Boolean,
    leadingIcon: @Composable (() -> Unit)?,
    trailingIcon: @Composable (() -> Unit)?,
    containerColor: Color = Color.Unspecified,
    idleBorderColor: Color = Color.Transparent,
    content: @Composable () -> Unit,
) {
    val themeColor = NexioTheme.colorScheme.primary
    // 对话框内面板本身已偏亮/偏暗，沿用 secondaryContainer 会糊成一片，改用半透明叠加色。
    val backgroundColor = when {
        containerColor.isSpecified -> containerColor
        LocalNexioTextFieldInDialog.current ->
            if (NexioTheme.isDark) Color.White.copy(alpha = 0.1f) else Color.Black.copy(alpha = 0.06f)
        else -> NexioTheme.colorScheme.secondaryContainer
    }
    val labelColor = NexioTheme.colorScheme.onSurfaceVariantActions

    val labelState = remember(text, label, useLabelAsPlaceholder) {
        when {
            label.isEmpty() -> LabelAnimState.Hidden
            useLabelAsPlaceholder && text.isNotEmpty() -> LabelAnimState.Placeholder
            text.isNotEmpty() -> LabelAnimState.Floating
            else -> LabelAnimState.Normal
        }
    }

    val borderColor by animateColorAsState(if (isFocused) themeColor else idleBorderColor)
    val borderWidth by animateDpAsState(
        when {
            isFocused -> 2.dp
            idleBorderColor.alpha > 0f -> 1.dp
            else -> 0.dp
        },
    )

    val labelAnim by animateDpAsState(
        when (labelState) {
            LabelAnimState.Floating -> -insideMargin.height / 2
            LabelAnimState.Placeholder, LabelAnimState.Normal -> 0.dp
            LabelAnimState.Hidden -> 0.dp
        },
    )
    val labelFontSize by animateDpAsState(
        when (labelState) {
            LabelAnimState.Floating -> 10.dp
            else -> 17.dp
        },
    )

    Box(
        modifier = modifier
            .continuousBackground(color = backgroundColor, cornerRadius = cornerRadius)
            .continuousBorder(width = borderWidth, color = borderColor, cornerRadius = cornerRadius),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            leadingIcon?.invoke()
            Box(
                modifier = Modifier
                    .weight(1f)
                    .padding(
                        start = insideMargin.width,
                        end = insideMargin.width,
                        top = insideMargin.height,
                        bottom = insideMargin.height,
                    ),
                contentAlignment = Alignment.TopStart,
            ) {
                if (labelState == LabelAnimState.Floating ||
                    (labelState == LabelAnimState.Normal && !useLabelAsPlaceholder)
                ) {
                    NexioText(
                        text = label,
                        fontSize = labelFontSize.value.sp,
                        color = labelColor,
                        fontWeight = FontWeight.Medium,
                        modifier = Modifier.offset { IntOffset(0, labelAnim.roundToPx()) },
                        textAlign = TextAlign.Start,
                    )
                }
                Box(
                    modifier = Modifier.offset(
                        y = if (labelState == LabelAnimState.Floating) insideMargin.height / 2 else 0.dp,
                    ),
                    contentAlignment = Alignment.CenterStart,
                ) {
                    content()
                }
            }
            trailingIcon?.invoke()
        }
    }
}
