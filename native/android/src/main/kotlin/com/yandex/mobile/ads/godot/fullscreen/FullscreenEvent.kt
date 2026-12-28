package com.yandex.mobile.ads.godot.fullscreen

import org.godotengine.godot.Dictionary

internal class FullscreenEvent(
    val loaderId: Long,
    val adId: Long,
    val name: String,
    val data: Dictionary = Dictionary(),
) {

    companion object {

        fun pluginError(
            description: String,
            code: Int,
            adUnitId: String,
            isRetryable: Boolean = false,
        ): Dictionary = Dictionary().apply {
            put("origin", "plugin")
            put("description", description)
            put("plugin_code", code)
            put("ad_unit_id", adUnitId)
            put("retryable", isRetryable)
        }

        fun nativeError(description: String, code: Int?, adUnitId: String): Dictionary = Dictionary().apply {
            put("origin", "native")
            put("description", description)
            put("native_code", code?.toString())
            put("ad_unit_id", adUnitId)
        }
    }
}
