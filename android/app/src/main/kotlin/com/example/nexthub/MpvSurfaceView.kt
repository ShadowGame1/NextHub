package com.example.nexthub

import android.app.Activity
import android.content.Context
import android.content.pm.ActivityInfo
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.PixelFormat
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.PixelCopy
import android.view.Surface
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.View
import java.util.concurrent.Executors
import android.view.ViewGroup
import android.widget.FrameLayout
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.ByteArrayOutputStream
import kotlin.math.roundToInt

internal class MpvSurfaceRegistry {
    @Volatile
    private var activeSurface: SurfaceView? = null
    @Volatile
    private var updateAspectRatio: ((Double) -> Unit)? = null
    @Volatile
    private var videoAspectRatio: Double? = null

    // Harbor crop presets applied at the surface level: the native
    // mediacodec_embed path ignores mpv's panscan / aspect-override /
    // equalizer properties, so fit/fill/stretch/ratio scale the SurfaceView.
    @Volatile
    private var scaleMode: String = "fit"
    @Volatile
    private var scaleRatio: Double? = null
    @Volatile
    private var updateScaleMode: ((String, Double?) -> Unit)? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    fun setActive(
        surfaceView: SurfaceView,
        aspectRatioUpdater: (Double) -> Unit,
        scaleModeUpdater: (String, Double?) -> Unit,
    ) {
        activeSurface = surfaceView
        updateAspectRatio = aspectRatioUpdater
        updateScaleMode = scaleModeUpdater
        videoAspectRatio?.let(aspectRatioUpdater)
        scaleModeUpdater(scaleMode, scaleRatio)
    }

    fun clear(surfaceView: SurfaceView) {
        if (activeSurface === surfaceView) {
            activeSurface = null
            updateAspectRatio = null
        }
    }

    fun setVideoAspectRatio(aspectRatio: Double) {
        videoAspectRatio = aspectRatio.takeIf { it.isFinite() && it in 0.2..5.0 }
        videoAspectRatio?.let { ratio ->
            mainHandler.post { updateAspectRatio?.invoke(ratio) }
        }
    }

    fun setSurfaceScaleMode(mode: String, ratio: Double?) {
        scaleMode = when (mode) {
            "fill", "stretch", "ratio" -> mode
            else -> "fit"
        }
        scaleRatio = ratio?.takeIf { it.isFinite() && it in 0.2..5.0 }
        mainHandler.post { updateScaleMode?.invoke(scaleMode, scaleRatio) }
    }

    fun capture(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) {
            result.error("pixel_copy_unavailable", "Surface capture requires Android 7.0 or later.", null)
            return
        }
        val surfaceView = activeSurface
        if (surfaceView == null || !surfaceView.holder.surface.isValid) {
            result.error("surface_unavailable", "The video surface is not ready.", null)
            return
        }
        val width = surfaceView.width
        val height = surfaceView.height
        if (width <= 0 || height <= 0) {
            result.error("surface_unavailable", "The video surface has no visible size.", null)
            return
        }

        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        PixelCopy.request(surfaceView, bitmap, { status ->
            try {
                if (status != PixelCopy.SUCCESS) {
                    result.error("pixel_copy_failed", "Android could not capture the video surface ($status).", null)
                    return@request
                }
                val output = ByteArrayOutputStream()
                bitmap.compress(Bitmap.CompressFormat.PNG, 100, output)
                result.success(output.toByteArray())
            } catch (error: Throwable) {
                result.error("pixel_copy_failed", error.message ?: "Could not capture the video surface.", null)
            } finally {
                bitmap.recycle()
            }
        }, mainHandler)
    }
}

internal class MpvSurfaceViewFactory(
    private val channel: MethodChannel,
    private val registry: MpvSurfaceRegistry,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView =
        MpvSurfacePlatformView(context, channel, registry)
}

private class MpvSurfacePlatformView(
    context: Context,
    private val channel: MethodChannel,
    private val registry: MpvSurfaceRegistry,
) : PlatformView, SurfaceHolder.Callback {
    private val rootView = FrameLayout(context).apply {
        setBackgroundColor(Color.BLACK)
        clipChildren = true
        clipToPadding = true
    }
    private val surfaceView = SurfaceView(context)
    private val mainHandler = Handler(Looper.getMainLooper())
    // Off-main-thread surface-ref cleanup: see detachSurface().
    private val refCleanupExecutor = Executors.newSingleThreadExecutor()
    private var surfaceReference = 0L
    private var videoAspectRatio: Double? = null
    private var scaleMode: String = "fit"
    private var scaleRatio: Double? = null

    init {
        surfaceView.holder.setFormat(PixelFormat.OPAQUE)
        rootView.addView(
            surfaceView,
            FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
                android.view.Gravity.CENTER,
            ),
        )
        rootView.addOnLayoutChangeListener { _, _, _, _, _, _, _, _, _ ->
            updateSurfaceBounds()
        }
        surfaceView.holder.addCallback(this)
    }

    override fun getView(): View = rootView

    fun setVideoAspectRatio(aspectRatio: Double) {
        videoAspectRatio = aspectRatio.takeIf { it.isFinite() && it in 0.2..5.0 }
        mainHandler.post { updateSurfaceBounds() }
    }

    fun setSurfaceScaleMode(mode: String, ratio: Double?) {
        scaleMode = when (mode) {
            "fill", "stretch", "ratio" -> mode
            else -> "fit"
        }
        scaleRatio = ratio?.takeIf { it.isFinite() && it in 0.2..5.0 }
        mainHandler.post { updateSurfaceBounds() }
    }

    private fun updateSurfaceBounds() {
        val availableWidth = rootView.width
        val availableHeight = rootView.height
        if (availableWidth <= 0 || availableHeight <= 0) return

        val (width, height) = when (scaleMode) {
            "stretch" -> availableWidth to availableHeight
            else -> {
                val ratio = when (scaleMode) {
                    "fill" -> scaleRatio ?: videoAspectRatio
                    "ratio" -> scaleRatio
                    else -> videoAspectRatio
                }
                if (ratio == null || ratio <= 0.0) {
                    availableWidth to availableHeight
                } else if (scaleMode == "fill") {
                    // Cover the whole surface; the overflow is clipped.
                    if (availableWidth.toDouble() / availableHeight > ratio) {
                        availableWidth to
                            (availableWidth / ratio).roundToInt()
                                .coerceAtLeast(1)
                    } else {
                        (availableHeight * ratio).roundToInt()
                            .coerceAtLeast(1) to availableHeight
                    }
                } else {
                    // Fit: letterbox inside the available area.
                    if (availableWidth.toDouble() / availableHeight > ratio) {
                        (availableHeight * ratio).roundToInt()
                            .coerceAtLeast(1) to availableHeight
                    } else {
                        availableWidth to
                            (availableWidth / ratio).roundToInt()
                                .coerceAtLeast(1)
                    }
                }
            }
        }
        val old = surfaceView.layoutParams as? FrameLayout.LayoutParams
        if (old != null && old.width == width && old.height == height) return
        surfaceView.layoutParams = FrameLayout.LayoutParams(
            width,
            height,
            android.view.Gravity.CENTER,
        )
    }

    override fun dispose() {
        surfaceView.holder.removeCallback(this)
        detachSurface()
    }

    override fun surfaceCreated(holder: SurfaceHolder) {
        attachSurface(holder.surface, holder.surfaceFrame.width(), holder.surfaceFrame.height())
    }

    override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {
        if (surfaceReference == 0L) {
            attachSurface(holder.surface, width, height)
        } else {
            channel.invokeMethod(
                "surfaceChanged",
                mapOf("surfaceRef" to surfaceReference, "width" to width, "height" to height),
            )
        }
    }

    override fun surfaceDestroyed(holder: SurfaceHolder) {
        detachSurface()
    }

    // Other HDR players (mpv-android, Just Player) flag the activity window
    // as HDR while a video surface is attached — that's what lets the
    // display pipeline drive HDR brightness independent of the user's
    // brightness slider on several OEM builds.
    private fun applyWindowHdrMode(enabled: Boolean) {
        val activity = (rootView.context as? Activity) ?: return
        try {
            activity.window.colorMode =
                if (enabled) ActivityInfo.COLOR_MODE_HDR
                else ActivityInfo.COLOR_MODE_DEFAULT
        } catch (_: Throwable) {
            // Some OEM builds refuse the mode switch; playback still works.
        }
    }

    private fun attachSurface(surface: Surface, width: Int, height: Int) {
        if (surfaceReference != 0L || !surface.isValid) return
        try {
            val helper = Class.forName("com.alexmercerind.mediakitandroidhelper.MediaKitAndroidHelper")
            val method = helper.getDeclaredMethod("newGlobalObjectRef", Any::class.java)
            method.isAccessible = true
            surfaceReference = (method.invoke(null, surface) as Number).toLong()
            if (surfaceReference == 0L) return
            registry.setActive(
                surfaceView,
                ::setVideoAspectRatio,
                ::setSurfaceScaleMode,
            )
            applyWindowHdrMode(true)
            channel.invokeMethod(
                "surfaceCreated",
                mapOf(
                    "surfaceRef" to surfaceReference,
                    "width" to width.coerceAtLeast(1),
                    "height" to height.coerceAtLeast(1),
                ),
            )
        } catch (error: Throwable) {
            channel.invokeMethod(
                "surfaceError",
                mapOf("message" to (error.message ?: "Could not attach the HDR video surface.")),
            )
        }
    }

    private fun detachSurface() {
        val reference = surfaceReference
        if (reference == 0L) return
        surfaceReference = 0L
        registry.clear(surfaceView)
        applyWindowHdrMode(false)
        channel.invokeMethod("surfaceDestroyed", mapOf("surfaceRef" to reference))
        // The global-ref cleanup runs off the main thread: deleting the ref
        // while mpv's decoder may still hold the dying surface blocked the
        // platform thread (the repeated mini↔player ANR).
        refCleanupExecutor.execute {
            try {
                Thread.sleep(5000)
            } catch (_: InterruptedException) {
            }
            try {
                val helper = Class.forName("com.alexmercerind.mediakitandroidhelper.MediaKitAndroidHelper")
                val method = helper.getDeclaredMethod(
                    "deleteGlobalObjectRef",
                    Long::class.javaPrimitiveType!!,
                )
                method.isAccessible = true
                method.invoke(null, reference)
            } catch (_: Throwable) {
                // The media_kit player may already have been disposed with its Surface.
            }
        }
    }
}
