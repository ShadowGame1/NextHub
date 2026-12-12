package com.example.nexthub

import android.Manifest
import android.content.ContentValues
import android.content.Intent
import android.graphics.Color
import android.content.pm.PackageManager
import android.media.MediaCodecInfo
import android.media.MediaCodecList
import android.database.Cursor
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.media.MediaScannerConnection
import android.net.Uri
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import androidx.core.view.WindowCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import com.stremio.mobile.server.JniStreamingServerController
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : AudioServiceActivity() {
    private var localMediaChannel: MethodChannel? = null
    private var torrentServerChannel: MethodChannel? = null
    private var mpvSurfaceChannel: MethodChannel? = null
    private var appUpdaterChannel: MethodChannel? = null
    private val mpvSurfaceRegistry = MpvSurfaceRegistry()
    private val torrentServerExecutor = Executors.newSingleThreadExecutor()
    private var pendingScanResult: MethodChannel.Result? = null
    private var pendingSubtitleResult: MethodChannel.Result? = null
    private var pendingFontResult: MethodChannel.Result? = null
    private var pendingVideoPickResult: MethodChannel.Result? = null
    private val videoPermissionRequestCode = 7412
    private val subtitlePickerRequestCode = 7413
    private val fontPickerRequestCode = 7414
    private val videoPickerRequestCode = 7415

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, false)
        window.statusBarColor = Color.TRANSPARENT
        window.navigationBarColor = Color.TRANSPARENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isStatusBarContrastEnforced = false
            window.isNavigationBarContrastEnforced = false
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            window.navigationBarDividerColor = Color.TRANSPARENT
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        appUpdaterChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.example.nexthub/app_updater",
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAppInfo" -> {
                        val info = packageManager.getPackageInfo(packageName, 0)
                        @Suppress("DEPRECATION")
                        val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                            info.longVersionCode
                        } else {
                            info.versionCode.toLong()
                        }
                        result.success(
                            mapOf(
                                "versionName" to (info.versionName ?: ""),
                                "versionCode" to versionCode,
                                "packageName" to packageName,
                                "supportedAbis" to Build.SUPPORTED_ABIS.toList(),
                            ),
                        )
                    }
                    "getUpdateDirectory" -> {
                        val directory = File(cacheDir, "updates")
                        if (!directory.exists() && !directory.mkdirs()) {
                            result.error("UPDATE_DIR", "Could not prepare update folder.", null)
                        } else {
                            result.success(directory.absolutePath)
                        }
                    }
                    "inspectApk" -> inspectUpdateApk(call, result)
                    "canInstallApps" -> result.success(packageManager.canRequestPackageInstalls())
                    "openInstallSettings" -> {
                        try {
                            startActivity(
                                Intent(
                                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                    Uri.parse("package:$packageName"),
                                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                            )
                            result.success(null)
                        } catch (error: Exception) {
                            result.error("UPDATE_SETTINGS", error.message, null)
                        }
                    }
                    "installApk" -> installUpdateApk(call, result)
                    else -> result.notImplemented()
                }
            }
        }
        localMediaChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.example.nexthub/local_media"
        )
        mpvSurfaceChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.example.nexthub/mpv_surface",
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "captureSurface" -> mpvSurfaceRegistry.capture(result)
                    "setSurfaceScaleMode" -> {
                        val mode = call.argument<String>("mode") ?: "fit"
                        val ratio = call.argument<Double>("ratio")
                        mpvSurfaceRegistry.setSurfaceScaleMode(mode, ratio)
                        result.success(null)
                    }
                    "setVideoAspectRatio" -> {
                        val aspectRatio = call.argument<Double>("aspectRatio")
                        if (aspectRatio == null || !aspectRatio.isFinite() || aspectRatio !in 0.2..5.0) {
                            result.error("invalid_aspect_ratio", "The video aspect ratio is invalid.", null)
                        } else {
                            mpvSurfaceRegistry.setVideoAspectRatio(aspectRatio)
                            result.success(null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "com.example.nexthub/mpv_surface",
            MpvSurfaceViewFactory(mpvSurfaceChannel!!, mpvSurfaceRegistry),
        )
        localMediaChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getDeviceIdentity" -> result.success(
                    mapOf(
                        "brand" to Build.BRAND,
                        "manufacturer" to Build.MANUFACTURER,
                        "model" to Build.MODEL,
                        "device" to Build.DEVICE,
                    )
                )
                "checkVideoPlaybackCapability" -> checkVideoPlaybackCapability(call, result)
                "scanDeviceVideos" -> scanDeviceVideos(result)
                "readLocalSidecar" -> readLocalSidecar(call, result)
                "pickSubtitle" -> pickSubtitle(result)
                "pickSubtitleFont" -> pickSubtitleFont(result)
                "pickVideoForLibrary" -> pickVideoForLibrary(result)
                "getAppDownloadsDirectory" -> getAppDownloadsDirectory(result)
                "getAppBackupsDirectory" -> getAppBackupsDirectory(result)
                "saveScreenshot" -> saveScreenshot(call, result)
                else -> result.notImplemented()
            }
        }
        torrentServerChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.example.nexthub/torrent_server"
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "startServer" -> startTorrentServer(result)
                    "stopServer" -> stopTorrentServer(result)
                    "getTorrentCacheSize" -> getTorrentCacheSize(result)
                    "clearTorrentCache" -> clearTorrentCache(result)
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun inspectUpdateApk(call: MethodCall, result: MethodChannel.Result) {
        try {
            val rawPath = call.argument<String>("path")
                ?: throw IllegalArgumentException("APK path is missing.")
            val apk = File(rawPath).canonicalFile
            val updatesDirectory = File(cacheDir, "updates").canonicalFile
            if (!apk.path.startsWith(updatesDirectory.path + File.separator) || !apk.isFile) {
                throw IllegalArgumentException("The downloaded APK is not available.")
            }
            @Suppress("DEPRECATION")
            val info = packageManager.getPackageArchiveInfo(apk.absolutePath, 0)
                ?: throw IllegalArgumentException("Android could not read the APK package.")
            @Suppress("DEPRECATION")
            val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                info.longVersionCode
            } else {
                info.versionCode.toLong()
            }
            result.success(
                mapOf(
                    "packageName" to info.packageName,
                    "versionName" to (info.versionName ?: ""),
                    "versionCode" to versionCode,
                ),
            )
        } catch (error: Exception) {
            result.error("INSPECT_APK", error.message ?: "Could not inspect the APK.", null)
        }
    }

    private fun installUpdateApk(call: MethodCall, result: MethodChannel.Result) {
        try {
            if (!packageManager.canRequestPackageInstalls()) {
                result.error("INSTALL_PERMISSION", "Allow Nexthub to install updates first.", null)
                return
            }
            val rawPath = call.argument<String>("path")
                ?: throw IllegalArgumentException("APK path is missing.")
            val apk = File(rawPath).canonicalFile
            val updatesDirectory = File(cacheDir, "updates").canonicalFile
            if (!apk.path.startsWith(updatesDirectory.path + File.separator) ||
                !apk.isFile || !apk.name.endsWith(".apk", ignoreCase = true)
            ) {
                throw IllegalArgumentException("The downloaded APK is not available.")
            }
            val uri = FileProvider.getUriForFile(
                this,
                "$packageName.updates",
                apk,
            )
            val installIntent = Intent(Intent.ACTION_INSTALL_PACKAGE).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(installIntent)
            result.success(true)
        } catch (error: Exception) {
            result.error("INSTALL_APK", error.message ?: "Could not start Android installer.", null)
        }
    }

    private fun getAppDownloadsDirectory(result: MethodChannel.Result) {
        try {
            val root = getExternalFilesDir(Environment.DIRECTORY_MOVIES) ?: filesDir
            val directory = File(root, "NextHub/Downloads")
            if (!directory.exists() && !directory.mkdirs()) {
                result.error("DOWNLOADS_DIR", "Could not create the downloads folder", null)
                return
            }
            result.success(directory.absolutePath)
        } catch (error: Exception) {
            result.error("DOWNLOADS_DIR", error.message ?: "Could not access downloads", null)
        }
    }

    private fun getAppBackupsDirectory(result: MethodChannel.Result) {
        try {
            val root = getExternalFilesDir(Environment.DIRECTORY_DOCUMENTS) ?: filesDir
            val directory = File(root, "NextHub/Backups")
            if (!directory.exists() && !directory.mkdirs()) {
                result.error("BACKUPS_DIR", "Could not create the backups folder", null)
                return
            }
            result.success(directory.absolutePath)
        } catch (error: Exception) {
            result.error("BACKUPS_DIR", error.message ?: "Could not access backups", null)
        }
    }

    private fun checkVideoPlaybackCapability(call: MethodCall, result: MethodChannel.Result) {
        try {
            val codec = call.argument<String>("codec")?.lowercase().orEmpty()
            val width = call.argument<Int>("width") ?: 0
            val height = call.argument<Int>("height") ?: 0
            val frameRate = (call.argument<Double>("frameRate") ?: 30.0).coerceIn(1.0, 120.0)
            val bitDepth = call.argument<Int>("bitDepth") ?: 8
            val mime = when {
                codec.contains("hevc") || codec.contains("h265") || codec.contains("hev1") || codec.contains("hvc1") -> "video/hevc"
                codec.contains("avc") || codec.contains("h264") -> "video/avc"
                codec.contains("av1") || codec.contains("av01") -> "video/av01"
                codec.contains("vp9") -> "video/x-vnd.on2.vp9"
                codec.contains("vp8") -> "video/x-vnd.on2.vp8"
                codec.contains("mpeg2") -> "video/mpeg2"
                codec.contains("mpeg4") -> "video/mp4v-es"
                codec.contains("dolby") || codec.contains("dvhe") || codec.contains("dvh1") -> "video/dolby-vision"
                else -> null
            }
            if (mime == null || width <= 0 || height <= 0) {
                result.success(mapOf("status" to "unknown", "reason" to "Video details are incomplete."))
                return
            }

            val requiredProfile = when {
                bitDepth >= 10 && mime == "video/hevc" -> MediaCodecInfo.CodecProfileLevel.HEVCProfileMain10
                bitDepth >= 10 && mime == "video/avc" -> MediaCodecInfo.CodecProfileLevel.AVCProfileHigh10
                else -> null
            }
            val targetPerformance = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                MediaCodecInfo.VideoCapabilities.PerformancePoint(
                    width,
                    height,
                    kotlin.math.ceil(frameRate).toInt(),
                )
            } else null

            val matchingHardwareDecoders = MediaCodecList(MediaCodecList.ALL_CODECS).codecInfos
                .filter { info ->
                    !info.isEncoder &&
                        info.supportedTypes.any { it.equals(mime, ignoreCase = true) } &&
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                            info.isHardwareAccelerated && !info.isSoftwareOnly
                        } else {
                            !info.name.startsWith("OMX.google.", ignoreCase = true) &&
                                !info.name.startsWith("c2.android.", ignoreCase = true)
                        }
                }

            if (matchingHardwareDecoders.isEmpty()) {
                result.success(
                    mapOf(
                        "status" to "unsupported",
                        "mime" to mime,
                        "reason" to "No hardware decoder is advertised for this codec.",
                    ),
                )
                return
            }

            var anySizeAndProfileSupported = false
            var hasPerformanceData = false
            var anyPerformancePointCovers = false
            var selectedDecoder: String? = null
            var selectedMaxWidth = 0
            var selectedMaxHeight = 0

            for (info in matchingHardwareDecoders) {
                val caps = try {
                    info.getCapabilitiesForType(mime)
                } catch (_: Exception) {
                    continue
                }
                val video = caps.videoCapabilities ?: continue
                val sizeAndRateSupported = try {
                    video.areSizeAndRateSupported(width, height, frameRate)
                } catch (_: Exception) {
                    false
                }
                val profileSupported = if (requiredProfile == null || caps.profileLevels.isEmpty()) {
                    true
                } else {
                    caps.profileLevels.any { it.profile == requiredProfile }
                }
                if (!sizeAndRateSupported || !profileSupported) continue

                anySizeAndProfileSupported = true
                selectedDecoder = info.name
                selectedMaxWidth = video.supportedWidths.upper
                selectedMaxHeight = video.supportedHeights.upper

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && targetPerformance != null) {
                    val points = video.supportedPerformancePoints.orEmpty()
                    if (points.isNotEmpty()) {
                        hasPerformanceData = true
                        if (points.any { it.covers(targetPerformance) }) {
                            anyPerformancePointCovers = true
                            break
                        }
                    }
                }
            }

            val status = when {
                !anySizeAndProfileSupported -> "unsupported"
                anyPerformancePointCovers -> "supported"
                hasPerformanceData -> "weak"
                width >= 3840 || height >= 2160 -> "unknown"
                else -> "supported"
            }
            val reason = when (status) {
                "unsupported" -> "The hardware decoder does not advertise support for this resolution or pixel depth."
                "weak" -> "The decoder supports this format, but its reported performance is below the video's target frame rate."
                "unknown" -> "Android did not provide enough performance data to confirm smooth 4K playback."
                else -> "The device reports a compatible hardware decoder."
            }
            result.success(
                mapOf(
                    "status" to status,
                    "mime" to mime,
                    "decoder" to selectedDecoder,
                    "maxWidth" to selectedMaxWidth,
                    "maxHeight" to selectedMaxHeight,
                    "reason" to reason,
                ),
            )
        } catch (error: Exception) {
            result.success(mapOf("status" to "unknown", "reason" to (error.message ?: "Capability check failed.")))
        }
    }

    private fun saveScreenshot(call: MethodCall, result: MethodChannel.Result) {
        try {
            val bytes = call.argument<ByteArray>("bytes")
                ?: throw IllegalArgumentException("Screenshot image data is missing.")
            val fileName = call.argument<String>("fileName")
                ?.takeIf { it.endsWith(".png", ignoreCase = true) }
                ?: "nexthub_${System.currentTimeMillis()}.png"

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val values = ContentValues().apply {
                    put(MediaStore.Images.Media.DISPLAY_NAME, fileName)
                    put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                    put(
                        MediaStore.Images.Media.RELATIVE_PATH,
                        "${Environment.DIRECTORY_PICTURES}/Nexthub",
                    )
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                }
                val uri = contentResolver.insert(
                    MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                    values,
                ) ?: throw IllegalStateException("Could not create a photo in the gallery.")
                try {
                    contentResolver.openOutputStream(uri, "w")?.use { output ->
                        output.write(bytes)
                    } ?: throw IllegalStateException("Could not open the new photo.")
                    contentResolver.update(
                        uri,
                        ContentValues().apply {
                            put(MediaStore.Images.Media.IS_PENDING, 0)
                        },
                        null,
                        null,
                    )
                } catch (error: Throwable) {
                    contentResolver.delete(uri, null, null)
                    throw error
                }
                result.success(uri.toString())
                return
            }

            val directory = File(
                getExternalFilesDir(Environment.DIRECTORY_PICTURES) ?: filesDir,
                "Nexthub",
            ).apply { mkdirs() }
            val image = File(directory, fileName)
            image.writeBytes(bytes)
            MediaScannerConnection.scanFile(
                this,
                arrayOf(image.absolutePath),
                arrayOf("image/png"),
                null,
            )
            result.success(image.absolutePath)
        } catch (error: Throwable) {
            result.error(
                "screenshot_save_failed",
                error.message ?: "Could not save screenshot.",
                null,
            )
        }
    }

    private fun startTorrentServer(result: MethodChannel.Result) {
        torrentServerExecutor.execute {
            try {
                val configDir = File(filesDir, "stream-server").apply { mkdirs() }
                val cacheDir = File(cacheDir, "stream-server").apply { mkdirs() }
                val baseUrl = JniStreamingServerController.start(
                    applicationContext,
                    configDir.absolutePath,
                    cacheDir.absolutePath,
                    11471,
                )
                if (baseUrl.isNullOrBlank()) {
                    throw IllegalStateException("Local streaming server returned no address.")
                }
                runOnUiThread { result.success(baseUrl) }
            } catch (error: Throwable) {
                runOnUiThread {
                    result.error(
                        "torrent_server_start_failed",
                        error.message ?: "Could not start the local streaming service.",
                        null,
                    )
                }
            }
        }
    }

    private fun stopTorrentServer(result: MethodChannel.Result) {
        torrentServerExecutor.execute {
            try {
                JniStreamingServerController.stop()
                runOnUiThread { result.success(null) }
            } catch (error: Throwable) {
                runOnUiThread {
                    result.error(
                        "torrent_server_stop_failed",
                        error.message ?: "Could not stop the local streaming service.",
                        null,
                    )
                }
            }
        }
    }

    private fun getTorrentCacheSize(result: MethodChannel.Result) {
        torrentServerExecutor.execute {
            try {
                val directory = torrentCacheDirectory()
                val size = directorySize(directory)
                runOnUiThread { result.success(size) }
            } catch (error: Throwable) {
                runOnUiThread {
                    result.error(
                        "torrent_cache_read_failed",
                        error.message ?: "Could not read torrent cache size.",
                        null,
                    )
                }
            }
        }
    }

    private fun clearTorrentCache(result: MethodChannel.Result) {
        torrentServerExecutor.execute {
            try {
                // Stop active torrents first so the engine releases open files.
                try {
                    JniStreamingServerController.stop()
                } catch (_: Throwable) {
                    // The server may not have been started on this ABI/session.
                }

                val appCacheDirectory = cacheDir.canonicalFile
                val torrentCacheDirectory = torrentCacheDirectory().canonicalFile
                if (torrentCacheDirectory.parentFile != appCacheDirectory ||
                    torrentCacheDirectory.name != "stream-server"
                ) {
                    throw SecurityException("Torrent cache path is outside the app cache directory.")
                }

                val freedBytes = directorySize(torrentCacheDirectory)
                torrentCacheDirectory.listFiles()?.forEach { child ->
                    if (!child.deleteRecursively()) {
                        throw IllegalStateException("Could not remove cached data from ${child.name}.")
                    }
                }
                runOnUiThread { result.success(freedBytes) }
            } catch (error: Throwable) {
                runOnUiThread {
                    result.error(
                        "torrent_cache_clear_failed",
                        error.message ?: "Could not clear torrent cache.",
                        null,
                    )
                }
            }
        }
    }

    private fun torrentCacheDirectory(): File = File(cacheDir, "stream-server")

    private fun directorySize(file: File): Long {
        if (!file.exists()) return 0L
        if (file.isFile) return file.length()
        return file.listFiles()?.sumOf(::directorySize) ?: 0L
    }

    private fun pickSubtitle(result: MethodChannel.Result) {
        if (pendingSubtitleResult != null) {
            result.error("picker_in_progress", "A subtitle picker is already open.", null)
            return
        }
        pendingSubtitleResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(
                Intent.EXTRA_MIME_TYPES,
                arrayOf("application/x-subrip", "text/plain", "application/octet-stream")
            )
        }
        try {
            startActivityForResult(intent, subtitlePickerRequestCode)
        } catch (error: Exception) {
            pendingSubtitleResult = null
            result.error("picker_unavailable", error.message, null)
        }
    }

    private fun pickSubtitleFont(result: MethodChannel.Result) {
        if (pendingFontResult != null) {
            result.error("picker_in_progress", "A font picker is already open.", null)
            return
        }
        pendingFontResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("font/ttf", "font/otf", "application/x-font-ttf", "application/vnd.ms-opentype", "application/octet-stream"))
        }
        try {
            startActivityForResult(intent, fontPickerRequestCode)
        } catch (error: Exception) {
            pendingFontResult = null
            result.error("picker_unavailable", error.message, null)
        }
    }

    private fun pickVideoForLibrary(result: MethodChannel.Result) {
        if (pendingVideoPickResult != null) {
            result.error("picker_in_progress", "A video picker is already open.", null)
            return
        }
        pendingVideoPickResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "video/*"
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
        }
        try {
            startActivityForResult(intent, videoPickerRequestCode)
        } catch (error: Exception) {
            pendingVideoPickResult = null
            result.error("picker_unavailable", error.message, null)
        }
    }

    private fun handleFontResult(resultCode: Int, data: Intent?) {
        val result = pendingFontResult ?: return
        pendingFontResult = null
        if (resultCode != RESULT_OK || data?.data == null) { result.success(null); return }
        try {
            val uri = data.data!!
            var name = "subtitle-font.ttf"
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val index = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (index >= 0 && !cursor.isNull(index)) name = cursor.getString(index)
                }
            }
            val extension = name.substringAfterLast('.', "").lowercase()
            if (extension !in setOf("ttf", "otf", "ttc")) {
                result.error("unsupported_font", "Choose a TTF, OTF or TTC font file.", null)
                return
            }
            val safeName = name.replace(Regex("[^A-Za-z0-9._-]"), "_")
            val cached = java.io.File(cacheDir, "subtitle_font_${System.currentTimeMillis()}_$safeName")
            contentResolver.openInputStream(uri)?.use { input -> cached.outputStream().use { output -> input.copyTo(output) } }
                ?: throw IllegalStateException("Could not read the selected font.")
            result.success(mapOf("path" to cached.absolutePath, "fileName" to name))
        } catch (error: Exception) {
            result.error("font_read_failed", error.message, null)
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == videoPickerRequestCode) {
            handleVideoPickerResult(resultCode, data)
            return
        }
        if (requestCode == fontPickerRequestCode) {
            handleFontResult(resultCode, data)
            return
        }
        if (requestCode != subtitlePickerRequestCode) return
        val result = pendingSubtitleResult ?: return
        pendingSubtitleResult = null
        if (resultCode != RESULT_OK || data?.data == null) {
            result.success(null)
            return
        }
        try {
            val uri = data.data!!
            var name = "subtitle.srt"
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val index = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (index >= 0 && !cursor.isNull(index)) name = cursor.getString(index)
                }
            }
            val extension = name.substringAfterLast('.', "srt").lowercase()
            if (extension !in setOf("srt", "ass", "ssa", "vtt", "sub", "idx")) {
                result.error("unsupported_subtitle", "Choose an SRT, ASS, SSA, VTT, SUB or IDX file.", null)
                return
            }
            val safeName = name.replace(Regex("[^A-Za-z0-9._-]"), "_")
            val cached = java.io.File(cacheDir, "subtitle_${System.currentTimeMillis()}_$safeName")
            contentResolver.openInputStream(uri)?.use { input ->
                cached.outputStream().use { output -> input.copyTo(output) }
            } ?: throw IllegalStateException("Could not read the selected file.")
            result.success(mapOf("path" to cached.absolutePath, "fileName" to name))
        } catch (error: Exception) {
            result.error("subtitle_read_failed", error.message, null)
        }
    }

    private fun handleVideoPickerResult(resultCode: Int, data: Intent?) {
        val result = pendingVideoPickResult ?: return
        pendingVideoPickResult = null
        if (resultCode != RESULT_OK || data?.data == null) {
            result.success(null)
            return
        }
        try {
            val uri = data.data!!
            val readPermission = data.flags and Intent.FLAG_GRANT_READ_URI_PERMISSION
            if (readPermission != 0) {
                try {
                    contentResolver.takePersistableUriPermission(uri, readPermission)
                } catch (_: Exception) {
                    // Some document providers grant temporary access only.
                }
            }

            var name = uri.lastPathSegment?.substringAfterLast('/') ?: "Video"
            var sizeBytes = 0L
            contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE),
                null,
                null,
                null
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val nameIndex = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (nameIndex >= 0 && !cursor.isNull(nameIndex)) name = cursor.getString(nameIndex)
                    val sizeIndex = cursor.getColumnIndex(OpenableColumns.SIZE)
                    if (sizeIndex >= 0 && !cursor.isNull(sizeIndex)) sizeBytes = cursor.getLong(sizeIndex)
                }
            }

            var path: String? = null
            try {
                contentResolver.query(uri, arrayOf(MediaStore.Video.Media.DATA), null, null, null)?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val pathIndex = cursor.getColumnIndex(MediaStore.Video.Media.DATA)
                        if (pathIndex >= 0 && !cursor.isNull(pathIndex)) path = cursor.getString(pathIndex)
                    }
                }
            } catch (_: Exception) {
                // SAF providers do not have to expose a filesystem path.
            }
            val location = path?.takeIf { it.isNotBlank() } ?: uri.toString()
            if (sizeBytes <= 0L && path != null) sizeBytes = java.io.File(path!!).length()
            result.success(
                mapOf(
                    "location" to location,
                    "fileName" to name,
                    "sizeBytes" to sizeBytes,
                    "durationMs" to 0L,
                    "nfo" to readNfoSidecar(location, name).orEmpty()
                )
            )
        } catch (error: Exception) {
            result.error("video_read_failed", error.message, null)
        }
    }

    private fun readNfoSidecar(videoPath: String, displayName: String): Map<String, String>? {
        if (videoPath.startsWith("content://")) return null
        return try {
            val video = File(videoPath).canonicalFile
            val parent = video.parentFile ?: return null
            val stem = video.nameWithoutExtension
            val candidateNames = listOf(
                "$stem.nfo",
                "movie.nfo",
                "tvshow.nfo",
            )
            val candidate = candidateNames
                .map { File(parent, it).canonicalFile }
                .firstOrNull { it.parentFile == parent && it.isFile && it.length() <= 2 * 1024 * 1024 }
                ?: return null
            val xml = candidate.readText(Charsets.UTF_8)
            fun text(tag: String): String? {
                val match = Regex(
                    "(?is)<$tag(?:\\s[^>]*)?>(.*?)</$tag>"
                ).find(xml)
                return match?.groupValues?.getOrNull(1)
                    ?.replace(Regex("<[^>]+>"), "")
                    ?.trim()
                    ?.takeIf { it.isNotEmpty() }
            }
            val unique = Regex(
                "(?is)<uniqueid[^>]*type=[\\\"'](tmdb|imdb)[\\\"'][^>]*>(.*?)</uniqueid>"
            ).findAll(xml).associate { match ->
                match.groupValues[1].lowercase() to match.groupValues[2].trim()
            }
            buildMap {
                put("title", text("title") ?: text("originaltitle") ?: displayName)
                text("showtitle")?.let { put("showTitle", it) }
                (text("year") ?: text("premiered")?.take(4))?.let { put("year", it) }
                (text("plot") ?: text("outline"))?.let { put("plot", it) }
                (unique["tmdb"] ?: text("tmdbid"))?.let { put("tmdbId", it) }
                (unique["imdb"] ?: text("imdbid"))?.let { put("imdbId", it) }
                val thumb = Regex("(?is)<thumb[^>]*aspect=[\\\"']poster[\\\"'][^>]*>(.*?)</thumb>")
                    .find(xml)?.groupValues?.getOrNull(1)?.trim()
                thumb?.let { put("poster", it) }
                val fanart = Regex("(?is)<fanart[^>]*>.*?<thumb[^>]*>(.*?)</thumb>.*?</fanart>")
                    .find(xml)?.groupValues?.getOrNull(1)?.trim()
                fanart?.let { put("backdrop", it) }
            }
        } catch (_: Throwable) {
            null
        }
    }

    private fun readLocalSidecar(call: MethodCall, result: MethodChannel.Result) {
        val videoPath = call.argument<String>("path")
        val targetNames = call.argument<List<String>>("names").orEmpty()
        if (videoPath.isNullOrBlank() || targetNames.isEmpty()) {
            result.success(null)
            return
        }
        try {
            val videoFile = File(videoPath)
            val parent = videoFile.parentFile?.canonicalFile ?: run {
                result.success(null)
                return
            }
            val root = Environment.getExternalStorageDirectory().canonicalFile
            if (!parent.path.startsWith(root.path + File.separator)) {
                result.error("invalid_sidecar_path", "The sidecar must be next to a media file on shared storage.", null)
                return
            }
            val candidate = targetNames.asSequence()
                .map { File(parent, it) }
                .firstOrNull { it.isFile && it.canonicalFile.parentFile == parent }
            if (candidate == null || candidate.length() > 2 * 1024 * 1024) {
                result.success(null)
                return
            }
            result.success(candidate.readText(Charsets.UTF_8))
        } catch (error: Exception) {
            result.error("sidecar_read_failed", error.message ?: "Could not read local metadata.", null)
        }
    }

    private fun scanDeviceVideos(result: MethodChannel.Result) {
        if (hasVideoPermission()) {
            result.success(queryDeviceVideos())
            return
        }
        if (pendingScanResult != null) {
            result.error("scan_in_progress", "A device scan is already waiting for permission.", null)
            return
        }
        pendingScanResult = result
        val permissions = when {
            Build.VERSION.SDK_INT >= 34 -> arrayOf(
                Manifest.permission.READ_MEDIA_VIDEO,
                Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED
            )
            Build.VERSION.SDK_INT >= 33 -> arrayOf(Manifest.permission.READ_MEDIA_VIDEO)
            else -> arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
        }
        requestPermissions(permissions, videoPermissionRequestCode)
    }

    private fun hasVideoPermission(): Boolean {
        if (Build.VERSION.SDK_INT >= 34) {
            return ContextCompat.checkSelfPermission(this, Manifest.permission.READ_MEDIA_VIDEO) == PackageManager.PERMISSION_GRANTED ||
                ContextCompat.checkSelfPermission(this, Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED) == PackageManager.PERMISSION_GRANTED
        }
        val permission = if (Build.VERSION.SDK_INT >= 33) {
            Manifest.permission.READ_MEDIA_VIDEO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
        return ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED
    }

    @Suppress("DEPRECATION")
    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != videoPermissionRequestCode) return
        val result = pendingScanResult ?: return
        pendingScanResult = null
        if (hasVideoPermission() || grantResults.any { it == PackageManager.PERMISSION_GRANTED }) {
            result.success(queryDeviceVideos())
        } else {
            result.error("permission_denied", "Video library permission was not granted.", null)
        }
    }

    private fun queryDeviceVideos(): List<Map<String, Any>> {
        val collection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
        } else {
            MediaStore.Video.Media.EXTERNAL_CONTENT_URI
        }
        val projection = arrayOf(
            MediaStore.Video.Media._ID,
            MediaStore.Video.Media.DISPLAY_NAME,
            MediaStore.Video.Media.DATA,
            MediaStore.Video.Media.DURATION,
            MediaStore.Video.Media.SIZE,
            MediaStore.Video.Media.WIDTH,
            MediaStore.Video.Media.HEIGHT
        )
        val videos = mutableListOf<Map<String, Any>>()
        var cursor: Cursor? = null
        try {
            cursor = contentResolver.query(
                collection,
                projection,
                null,
                null,
                "${MediaStore.Video.Media.DATE_ADDED} DESC"
            )
            cursor?.use { rows ->
                val total = rows.count
                reportScanProgress(if (total == 0) 1.0 else 0.0)
                val idIndex = rows.getColumnIndexOrThrow(MediaStore.Video.Media._ID)
                val nameIndex = rows.getColumnIndexOrThrow(MediaStore.Video.Media.DISPLAY_NAME)
                val pathIndex = rows.getColumnIndex(MediaStore.Video.Media.DATA)
                val durationIndex = rows.getColumnIndex(MediaStore.Video.Media.DURATION)
                val sizeIndex = rows.getColumnIndex(MediaStore.Video.Media.SIZE)
                val widthIndex = rows.getColumnIndex(MediaStore.Video.Media.WIDTH)
                val heightIndex = rows.getColumnIndex(MediaStore.Video.Media.HEIGHT)
                var scanned = 0
                val updateEvery = (total / 20).coerceAtLeast(1)
                while (rows.moveToNext()) {
                    val id = rows.getLong(idIndex)
                    val uri = android.content.ContentUris.withAppendedId(collection, id)
                    val dataPath = if (pathIndex >= 0 && !rows.isNull(pathIndex)) rows.getString(pathIndex) else null
                    val location = dataPath?.takeIf { it.isNotBlank() } ?: uri.toString()
                    val name = if (!rows.isNull(nameIndex)) rows.getString(nameIndex) else "Video"
                    videos.add(
                        mapOf(
                            "location" to location,
                            "contentUri" to uri.toString(),
                            "fileName" to name,
                            "durationMs" to if (durationIndex >= 0 && !rows.isNull(durationIndex)) rows.getLong(durationIndex) else 0L,
                            "sizeBytes" to if (sizeIndex >= 0 && !rows.isNull(sizeIndex)) rows.getLong(sizeIndex) else 0L,
                            "width" to if (widthIndex >= 0 && !rows.isNull(widthIndex)) rows.getInt(widthIndex) else 0,
                            "height" to if (heightIndex >= 0 && !rows.isNull(heightIndex)) rows.getInt(heightIndex) else 0,
                            "nfo" to readNfoSidecar(location, name).orEmpty()
                        )
                    )
                    scanned++
                    if (scanned % updateEvery == 0 || scanned == total) {
                        reportScanProgress(scanned.toDouble() / total.toDouble())
                    }
                }
            }
        } finally {
            cursor?.close()
        }
        return videos
    }

    private fun reportScanProgress(progress: Double) {
        runOnUiThread {
            localMediaChannel?.invokeMethod("scanProgress", progress)
        }
    }
}
