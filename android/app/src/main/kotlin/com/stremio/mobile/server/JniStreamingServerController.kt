package com.stremio.mobile.server

import android.content.Context

/** JNI bridge exported by the MIT-licensed local stream-server engine. */
class JniStreamingServerController private constructor() {
    companion object {
        init {
            System.loadLibrary("stream_server")
        }

        @JvmStatic
        private external fun startServerNative(
            context: Context,
            configDir: String,
            cacheDir: String,
            port: Int,
        ): String?

        @JvmStatic
        private external fun stopServerNative()

        @JvmStatic
        fun start(context: Context, configDir: String, cacheDir: String, port: Int): String? =
            startServerNative(context, configDir, cacheDir, port)

        @JvmStatic
        fun stop() = stopServerNative()
    }
}
