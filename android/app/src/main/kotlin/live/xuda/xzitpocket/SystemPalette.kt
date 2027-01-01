package live.xuda.xzitpocket

import android.R.color
import android.content.Context
import android.os.Build
import androidx.annotation.RequiresApi

/** Resolve both brightness modes even if the app theme differs from the device. */
@RequiresApi(31)
internal class SystemPalette(context: Context, private val dark: Boolean) {
    private fun Context.tone(light: Int, night: Int) = getColor(if (dark) night else light)

    val colors =
        with(context) {
            // Material 3 resolves the named roles on Android 14 and newer.
            if (Build.VERSION.SDK_INT >= 34)
                mapOf(
                    "primary" to tone(color.system_primary_light, color.system_primary_dark),
                    "primaryContainer" to
                        tone(color.system_primary_container_light, color.system_primary_container_dark),
                    "surfaceContainer" to
                        tone(color.system_surface_container_light, color.system_surface_container_dark),
                    "surfaceContainerLow" to
                        tone(color.system_surface_container_low_light, color.system_surface_container_low_dark),
                    "secondary" to tone(color.system_secondary_light, color.system_secondary_dark),
                    "tertiary" to tone(color.system_tertiary_light, color.system_tertiary_dark),
                    "secondaryContainer" to
                        tone(color.system_secondary_container_light, color.system_secondary_container_dark),
                    "tertiaryContainer" to
                        tone(color.system_tertiary_container_light, color.system_tertiary_container_dark),
                    "onPrimary" to tone(color.system_on_primary_light, color.system_on_primary_dark),
                    "onPrimaryContainer" to
                        tone(color.system_on_primary_container_light, color.system_on_primary_container_dark),
                    "onSecondaryContainer" to
                        tone(color.system_on_secondary_container_light, color.system_on_secondary_container_dark),
                    "onTertiaryContainer" to
                        tone(color.system_on_tertiary_container_light, color.system_on_tertiary_container_dark),
                    "surface" to tone(color.system_surface_light, color.system_surface_dark),
                    "background" to tone(color.system_background_light, color.system_background_dark),
                    "onSurface" to tone(color.system_on_surface_light, color.system_on_surface_dark),
                    "onSurfaceVariant" to
                        tone(color.system_on_surface_variant_light, color.system_on_surface_variant_dark),
                    "outlineVariant" to
                        tone(color.system_outline_variant_light, color.system_outline_variant_dark),
                )
            else
                mapOf(
                    "primary" to tone(color.system_accent1_600, color.system_accent1_200),
                    "primaryContainer" to tone(color.system_accent1_100, color.system_accent1_700),
                    "surfaceContainer" to tone(color.system_neutral1_50, color.system_neutral1_900),
                    "surfaceContainerLow" to tone(color.system_neutral1_10, color.system_neutral1_800),
                    "secondary" to tone(color.system_accent2_600, color.system_accent2_200),
                    "tertiary" to tone(color.system_accent3_600, color.system_accent3_200),
                    "secondaryContainer" to tone(color.system_accent2_100, color.system_accent2_700),
                    "tertiaryContainer" to tone(color.system_accent3_100, color.system_accent3_700),
                    "onPrimary" to tone(color.system_accent1_0, color.system_accent1_800),
                    "onPrimaryContainer" to tone(color.system_accent1_900, color.system_accent1_100),
                    "onSecondaryContainer" to tone(color.system_accent2_900, color.system_accent2_100),
                    "onTertiaryContainer" to tone(color.system_accent3_900, color.system_accent3_100),
                    "surface" to tone(color.system_neutral1_10, color.system_neutral1_800),
                    "background" to tone(color.system_neutral1_50, color.system_neutral1_900),
                    "onSurface" to tone(color.system_neutral1_900, color.system_neutral1_100),
                    "onSurfaceVariant" to tone(color.system_neutral2_700, color.system_neutral2_200),
                    "outlineVariant" to tone(color.system_neutral2_200, color.system_neutral2_700),
                )
        }

    fun course(index: Int) =
        colors.getValue(
            when (index) {
                0 -> "primary"
                1 -> "secondary"
                else -> "tertiary"
            }
        )
}
