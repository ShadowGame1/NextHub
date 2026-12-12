package com.example.nexthub

import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Home
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.dp

private val NavPink = Color(0xFFF04FCE)
private val NavAmber = Color(0xFFFFBD62)
private val NavGlass = Color(0xFF171522).copy(alpha = 0.52f)
private val NavEdge = Color.White.copy(alpha = 0.28f)

@Composable
fun GlassNavBar(
    selectedIndex: Int,
    onTabSelected: (Int) -> Unit,
    onSearchSelected: () -> Unit,
    modifier: Modifier = Modifier
) {
    val tabs = listOf("Home", "Explore", "Library")
    BoxWithConstraints(
        modifier = modifier.fillMaxWidth().padding(horizontal = 22.dp, vertical = 4.dp),
        contentAlignment = Alignment.Center
    ) {
        val searchSize = 76.dp
        val gap = 14.dp
        val capsuleWidth = maxWidth - searchSize - gap
        val itemWidth = capsuleWidth / tabs.size
        val selectedOffset by animateDpAsState(
            targetValue = itemWidth * selectedIndex.coerceIn(0, 2),
            animationSpec = spring(stiffness = Spring.StiffnessMediumLow),
            label = "selectedTabOffset"
        )

        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(
                modifier = Modifier.width(capsuleWidth).height(92.dp)
                    .clip(RoundedCornerShape(percent = 50))
                    .background(NavGlass)
                    .border(1.dp, NavEdge, RoundedCornerShape(percent = 50)),
                contentAlignment = Alignment.CenterStart
            ) {
                Box(
                    modifier = Modifier.padding(4.dp)
                        .graphicsLayer { translationX = selectedOffset.toPx() }
                        .width(itemWidth - 8.dp).height(84.dp)
                        .clip(RoundedCornerShape(percent = 50))
                        .background(Brush.horizontalGradient(listOf(NavPink.copy(alpha = 0.82f), NavAmber.copy(alpha = 0.72f))))
                        .border(1.dp, Color.White.copy(alpha = 0.34f), RoundedCornerShape(percent = 50))
                )
                Row(Modifier.fillMaxSize()) {
                    tabs.forEachIndexed { index, label ->
                        NavTab(
                            label = label,
                            selected = selectedIndex == index,
                            onClick = { onTabSelected(index) },
                            modifier = Modifier.width(itemWidth)
                        )
                    }
                }
            }

            Spacer(Modifier.width(gap))
            Box(
                modifier = Modifier.size(searchSize)
                    .clip(CircleShape)
                    .background(NavGlass)
                    .border(1.dp, NavEdge, CircleShape)
                    .clickable(onClick = onSearchSelected),
                contentAlignment = Alignment.Center
            ) {
                Icon(Icons.Rounded.Search, contentDescription = "Search", tint = Color.White.copy(alpha = 0.92f), modifier = Modifier.size(34.dp))
            }
        }
    }
}

@Composable
private fun NavTab(label: String, selected: Boolean, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (pressed) 0.96f else 1f,
        animationSpec = spring(stiffness = Spring.StiffnessMediumLow),
        label = "navPress"
    )
    val tint = Color.White.copy(alpha = if (selected) 1f else 0.72f)
    ColumnNavTab(
        label = label,
        tint = tint,
        modifier = modifier.fillMaxSize().graphicsLayer { scaleX = scale; scaleY = scale }
            .clickable(interactionSource = interaction, indication = null, onClick = onClick)
    )
}

@Composable
private fun ColumnNavTab(label: String, tint: Color, modifier: Modifier = Modifier) {
    androidx.compose.foundation.layout.Column(
        modifier = modifier.padding(vertical = 9.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = androidx.compose.foundation.layout.Arrangement.Center
    ) {
        when (label) {
            "Home" -> Icon(Icons.Rounded.Home, contentDescription = null, tint = tint, modifier = Modifier.size(34.dp))
            "Explore" -> Canvas(Modifier.size(34.dp)) {
                val tile = size.minDimension * 0.37f
                val gap = size.minDimension * 0.12f
                val start = (size.minDimension - tile * 2 - gap) / 2
                listOf(Offset(start, start), Offset(start + tile + gap, start), Offset(start, start + tile + gap), Offset(start + tile + gap, start + tile + gap)).forEach {
                    drawRoundRect(tint, it, Size(tile, tile), CornerRadius(tile * 0.18f))
                }
            }
            else -> Canvas(Modifier.size(34.dp)) {
                val w = size.width * 0.58f
                val x = (size.width - w) / 2f
                drawRoundRect(tint, Offset(x, size.height * 0.24f), Size(w, size.height * 0.56f), CornerRadius(size.width * 0.09f))
                drawRoundRect(tint, Offset(size.width * 0.34f, size.height * 0.12f), Size(size.width * 0.32f, size.height * 0.06f), CornerRadius(8f))
                drawRoundRect(tint, Offset(size.width * 0.39f, size.height * 0.02f), Size(size.width * 0.22f, size.height * 0.05f), CornerRadius(8f))
            }
        }
        Spacer(Modifier.height(3.dp))
        Text(text = label, style = MaterialTheme.typography.titleMedium, color = tint, maxLines = 1)
    }
}
