package com.yandex.mobile.ads.godot.banner

import android.app.Activity
import android.os.Handler
import android.os.Looper
import android.view.View
import com.yandex.mobile.ads.banner.BannerAdView
import org.godotengine.godot.Dictionary
import org.godotengine.godot.Godot

internal class BannerBridge(
    godot: Godot,
    viewFactory: (Activity) -> BannerAdView = ::BannerAdView,
    ui: Handler = Handler(Looper.getMainLooper()),
    deliver: (BannerEvent) -> Unit
) {

    private val ads = BannerAds(godot, ui, viewFactory, deliver)

    fun initialized() = ads.initialized()

    fun createRoot(activity: Activity): View = ads.createRoot(activity)

    fun load(
        id: String,
        generation: Long,
        request: Dictionary,
        size: Dictionary,
        position: Int,
        visible: Boolean
    ): Int {
        val mode = size["mode"] as? String ?: return ERR_INVALID_PARAMETER
        val width = (size["width"] as? Number)?.toDouble() ?: return ERR_INVALID_PARAMETER
        val height = (size["max_height"] as? Number)?.toDouble() ?: 0.0
        if (id.isEmpty() || position !in 0..1 || mode !in listOf("sticky", "inline") ||
            !width.isFinite() || width < 1 || width > Int.MAX_VALUE ||
            (mode == "inline" && (!height.isFinite() || height < 1 || height > Int.MAX_VALUE))
        ) return ERR_INVALID_PARAMETER
        return ads.load(id, generation, request, mode, width, height, position, visible)
    }

    fun setPosition(id: String, generation: Long, position: Int) {
        if (position in 0..1) ads.update(id, generation) { it.position = position }
    }

    fun setVisible(id: String, generation: Long, visible: Boolean) =
        ads.update(id, generation) { it.visible = visible }

    fun dispose(id: String, generation: Long) = ads.dispose(id, generation)

    fun shutdown() = ads.shutdown()
}

internal const val OK = 0
internal const val FAILED = 1
internal const val ERR_UNAVAILABLE = 2
internal const val ERR_UNCONFIGURED = 3
internal const val ERR_INVALID_PARAMETER = 31
