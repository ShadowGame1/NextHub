package com.example.nexthub

import android.os.Build
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.shape.CornerBasedShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.unit.dp

/** هل شريط الزجاج المائي مفعّل */
val LocalLiquidGlassEnabled = staticCompositionLocalOf { true }

fun isGlassSupported(sdkInt: Int = Build.VERSION.SDK_INT): Boolean = sdkInt >= Build.VERSION_CODES.S

/** إعدادات أبعاد وحواف زجاج Apple/BitChord الأصلية بالكامل */
internal val GLASS_EDGE_WIDTH = 0.5.dp
internal val GLASS_EDGE_COLOR = Color.White.copy(alpha = 0.18f)

private const val SURFACE_OPACITY = 0.38f
private const val DARK_BAR_OPACITY = 0.12f
private const val DARK_INDICATOR_OPACITY = 0.22f

@Composable
fun glassContentColor(): Color =
    if (MaterialTheme.colorScheme.surface.luminance() > 0.5f) Color.Black else Color.White

@Composable
fun glassIndicatorColor(): Color =
    if (MaterialTheme.colorScheme.surface.luminance() > 0.5f) {
        Color.White.copy(alpha = 0.5f)
    } else {
        Color.White.copy(alpha = DARK_INDICATOR_OPACITY)
    }

@Composable
fun glassBarTint(): Color =
    if (MaterialTheme.colorScheme.surface.luminance() > 0.5f) {
        Color.White.copy(alpha = 0.25f)
    } else {
        Color.White.copy(alpha = DARK_BAR_OPACITY)
    }

/**
 * التأثير المائي والزجاجي الأصلي لـ BitChord
 */
@Composable
fun Modifier.liquidGlass(
    shape: CornerBasedShape,
    surfaceTint: Color? = null,
): Modifier {
    val themeTint = if (MaterialTheme.colorScheme.surface.luminance() > 0.5f) {
        Color(0xFFFAFAFA)
    } else {
        Color(0xFF101018)
    }
    val effectiveTint = surfaceTint ?: themeTint.copy(alpha = SURFACE_OPACITY)

    return this
        .clip(shape)
        .background(color = effectiveTint, shape = shape)
        .border(width = GLASS_EDGE_WIDTH, color = GLASS_EDGE_COLOR, shape = shape)
}

@Composable
fun Modifier.lightweightLiquidGlass(
    shape: CornerBasedShape,
    fallbackColor: Color,
): Modifier {
    return liquidGlass(shape = shape, surfaceTint = fallbackColor)
}

@Composable
fun Modifier.liquidGlassRim(shape: CornerBasedShape): Modifier {
    return this.border(width = GLASS_EDGE_WIDTH, color = GLASS_EDGE_COLOR, shape = shape)
}