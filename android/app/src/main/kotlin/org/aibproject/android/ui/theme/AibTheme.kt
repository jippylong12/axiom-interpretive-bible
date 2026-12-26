package org.aibproject.android.ui.theme

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp
import androidx.core.view.WindowCompat
import org.aibproject.android.model.HighlightColor
import org.aibproject.android.model.MAX_READER_FONT_SCALE
import org.aibproject.android.model.MIN_READER_FONT_SCALE
import org.aibproject.android.model.ReaderLineSpacing
import org.aibproject.android.model.ThemeMode

val WarmArchivalBackground = Color(0xFFF7F3EB)
val WarmArchivalSurface = Color(0xFFFDFBF7)
val WarmArchivalSurfaceVariant = Color(0xFFEFE9DC)
val WarmArchivalOnBackground = Color(0xFF1D1A16)
val WarmArchivalOnSurfaceVariant = Color(0xFF4A443B)
val WarmArchivalOutline = Color(0xFFBFB39E)
val WarmArchivalOutlineVariant = Color(0xFFDCD3C2)
val WarmArchivalPrimary = Color(0xFF9A4420)
val WarmArchivalSecondary = Color(0xFF966B1D)

val ObsidianCodexBackground = Color(0xFF121317)
val ObsidianCodexSurface = Color(0xFF181A20)
val ObsidianCodexSurfaceVariant = Color(0xFF0D0E12)
val ObsidianCodexOnBackground = Color(0xFFEFE9DE)
val ObsidianCodexOnSurfaceVariant = Color(0xFFBEB6A8)
val ObsidianCodexOutline = Color(0xFF3C404C)
val ObsidianCodexOutlineVariant = Color(0xFF282B33)
val ObsidianCodexPrimary = Color(0xFFE0A958)
val ObsidianCodexSecondary = Color(0xFFE0A958)

val AibLightColorScheme = lightColorScheme(
    primary = WarmArchivalPrimary,
    onPrimary = WarmArchivalSurface,
    primaryContainer = Color(0xFFF4DFD4),
    onPrimaryContainer = Color(0xFF3B1406),
    secondary = WarmArchivalSecondary,
    onSecondary = WarmArchivalSurface,
    secondaryContainer = Color(0xFFF2E6CA),
    onSecondaryContainer = Color(0xFF322205),
    background = WarmArchivalBackground,
    onBackground = WarmArchivalOnBackground,
    surface = WarmArchivalSurface,
    onSurface = WarmArchivalOnBackground,
    surfaceVariant = WarmArchivalSurfaceVariant,
    onSurfaceVariant = WarmArchivalOnSurfaceVariant,
    outline = WarmArchivalOutline,
    outlineVariant = WarmArchivalOutlineVariant,
    inverseSurface = ObsidianCodexSurface,
    inverseOnSurface = ObsidianCodexOnBackground,
    inversePrimary = ObsidianCodexPrimary,
)

val AibDarkColorScheme = darkColorScheme(
    primary = ObsidianCodexPrimary,
    onPrimary = ObsidianCodexBackground,
    primaryContainer = Color(0xFF4A3514),
    onPrimaryContainer = Color(0xFFFCE2B8),
    secondary = ObsidianCodexSecondary,
    onSecondary = ObsidianCodexBackground,
    secondaryContainer = Color(0xFF3E3018),
    onSecondaryContainer = Color(0xFFFCE2B8),
    background = ObsidianCodexBackground,
    onBackground = ObsidianCodexOnBackground,
    surface = ObsidianCodexSurface,
    onSurface = ObsidianCodexOnBackground,
    surfaceVariant = ObsidianCodexSurfaceVariant,
    onSurfaceVariant = ObsidianCodexOnSurfaceVariant,
    outline = ObsidianCodexOutline,
    outlineVariant = ObsidianCodexOutlineVariant,
    inverseSurface = WarmArchivalSurface,
    inverseOnSurface = WarmArchivalOnBackground,
    inversePrimary = WarmArchivalPrimary,
)

object AibHighlightColors {
    fun swatch(color: HighlightColor): Color = when (color) {
        HighlightColor.GOLD -> Color(0xFFC9972C)
        HighlightColor.TERRACOTTA -> Color(0xFFB5542E)
        HighlightColor.SAGE -> Color(0xFF54825D)
        HighlightColor.INDIGO -> Color(0xFF4F66A3)
    }

    fun container(color: HighlightColor, darkTheme: Boolean): Color = when (color) {
        HighlightColor.GOLD -> if (darkTheme) Color(0x55C9972C) else Color(0x4DEBC766)
        HighlightColor.TERRACOTTA -> if (darkTheme) Color(0x55B5542E) else Color(0x40DC7D56)
        HighlightColor.SAGE -> if (darkTheme) Color(0x5554825D) else Color(0x407EAA87)
        HighlightColor.INDIGO -> if (darkTheme) Color(0x554F66A3) else Color(0x407E93C9)
    }
}

val AibTypography = Typography(
    displaySmall = TextStyle(
        fontFamily = FontFamily.Serif,
        fontWeight = FontWeight.SemiBold,
        fontSize = 30.sp,
        lineHeight = 36.sp,
    ),
    headlineMedium = TextStyle(
        fontFamily = FontFamily.Serif,
        fontWeight = FontWeight.SemiBold,
        fontSize = 24.sp,
        lineHeight = 30.sp,
    ),
    titleLarge = TextStyle(
        fontFamily = FontFamily.Serif,
        fontWeight = FontWeight.Medium,
        fontSize = 20.sp,
        lineHeight = 26.sp,
    ),
    titleMedium = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.SemiBold,
        fontSize = 16.sp,
        lineHeight = 22.sp,
    ),
    bodyLarge = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Normal,
        fontSize = 16.sp,
        lineHeight = 24.sp,
    ),
    bodyMedium = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Normal,
        fontSize = 14.sp,
        lineHeight = 20.sp,
    ),
    labelMedium = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Medium,
        fontSize = 12.sp,
        lineHeight = 16.sp,
        fontFeatureSettings = "tnum",
    ),
)

fun scriptureBodyStyle(
    fontScale: Float = 1.0f,
    lineSpacing: ReaderLineSpacing = ReaderLineSpacing.STANDARD,
): TextStyle {
    val clamped = fontScale.coerceIn(MIN_READER_FONT_SCALE, MAX_READER_FONT_SCALE)
    val fontSizeSp = 18f * clamped
    return TextStyle(
        fontFamily = FontFamily.Serif,
        fontWeight = FontWeight.Normal,
        fontSize = fontSizeSp.sp,
        lineHeight = (fontSizeSp * lineSpacing.multiplier).sp,
    )
}

fun tabularFiguresStyle(base: TextStyle): TextStyle =
    base.copy(fontFeatureSettings = "tnum")

@Composable
fun AibTheme(
    themeMode: ThemeMode = ThemeMode.SYSTEM,
    content: @Composable () -> Unit,
) {
    val darkTheme = when (themeMode) {
        ThemeMode.SYSTEM -> isSystemInDarkTheme()
        ThemeMode.LIGHT -> false
        ThemeMode.DARK -> true
    }
    val colorScheme = if (darkTheme) AibDarkColorScheme else AibLightColorScheme

    val view = LocalView.current
    if (!view.isInEditMode) {
        SideEffect {
            val window = view.context.findActivity()?.window ?: return@SideEffect
            WindowCompat.getInsetsController(window, view).apply {
                isAppearanceLightStatusBars = !darkTheme
                isAppearanceLightNavigationBars = !darkTheme
            }
        }
    }

    MaterialTheme(
        colorScheme = colorScheme,
        typography = AibTypography,
        content = content,
    )
}

private tailrec fun Context.findActivity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.findActivity()
    else -> null
}
