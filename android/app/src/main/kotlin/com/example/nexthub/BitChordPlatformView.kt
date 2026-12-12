package com.example.nexthub

import android.content.Context
import android.content.ContextWrapper
import android.view.View
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.ComposeView
import androidx.compose.ui.platform.ViewCompositionStrategy
import androidx.lifecycle.setViewTreeLifecycleOwner
import androidx.savedstate.setViewTreeSavedStateRegistryOwner
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

private const val NAVIGATION_CHANNEL = "com.example.nexthub/navigation"

class BitChordPlatformViewFactory(private val messenger: BinaryMessenger) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val creationParams = args as? Map<String, Any>
        return BitChordPlatformView(context, creationParams, messenger)
    }
}

class BitChordPlatformView(
    context: Context,
    creationParams: Map<String, Any>?,
    messenger: BinaryMessenger
) : PlatformView {
    private val channel = MethodChannel(messenger, NAVIGATION_CHANNEL)
    private val selectedIndex = mutableIntStateOf(((creationParams?.get("selectedIndex") as? Int) ?: 0).coerceIn(0, 3))

    private val composeView: ComposeView = ComposeView(context).apply {
        setViewCompositionStrategy(ViewCompositionStrategy.DisposeOnViewTreeLifecycleDestroyed)
        context.findActivity()?.let { activity ->
            setViewTreeLifecycleOwner(activity)
            setViewTreeSavedStateRegistryOwner(activity)
        }
        setContent {
            MaterialTheme {
                BitChordGlassContent(selectedIndex.intValue) { index ->
                    selectedIndex.intValue = index
                    channel.invokeMethod("onTabSelected", index)
                }
            }
        }
    }

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "setSelectedTab" -> {
                    val index = call.arguments as? Int
                    if (index == null || index !in 0..3) {
                        result.error("invalid_tab", "Tab index must be between 0 and 3", null)
                    } else {
                        selectedIndex.intValue = index
                        result.success(null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun getView(): View = composeView

    override fun dispose() {
        channel.setMethodCallHandler(null)
        composeView.disposeComposition()
    }
}

private tailrec fun Context.findActivity(): ComponentActivity? = when (this) {
    is ComponentActivity -> this
    is ContextWrapper -> baseContext.findActivity()
    else -> null
}

@androidx.compose.runtime.Composable
fun BitChordGlassContent(selectedIndex: Int, onTabSelected: (Int) -> Unit) {
    Box(modifier = Modifier.fillMaxSize()) {
                GlassNavBar(
                    selectedIndex = selectedIndex,
                    onTabSelected = onTabSelected,
                    onSearchSelected = {},
                )
    }
}
