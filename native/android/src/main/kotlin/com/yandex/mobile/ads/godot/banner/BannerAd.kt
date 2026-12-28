package com.yandex.mobile.ads.godot.banner

import android.app.Activity
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import com.yandex.mobile.ads.banner.BannerAdView
import com.yandex.mobile.ads.common.AdRequestError
import com.yandex.mobile.ads.common.ImpressionData
import com.yandex.mobile.ads.godot.common.AdRequestMapper
import org.godotengine.godot.Dictionary

internal class BannerAd(
    val id: String,
    val generation: Long,
    var position: Int,
    var visible: Boolean,
    private val ads: BannerAds
) {

    private var view: BannerAdView? = null
    private var loaded = false
    private var lastSize: Pair<Double, Double>? = null

    fun load(
        request: Dictionary,
        mode: String,
        width: Double,
        height: Double,
        viewFactory: (Activity) -> BannerAdView
    ) {
        if (!ads.current(this)) return
        val activity = ads.activity
        val overlay = ads.layout
        if (activity == null || activity.isFinishing || activity.isDestroyed ||
            overlay == null || !overlay.isAttachedToWindow
        ) {
            fail("Host Activity is unavailable")
            return
        }
        try {
            val configured = BannerSize.create(activity, mode, width, height)
            val banner = viewFactory(activity)
            view = banner
            if (!ads.current(this)) {
                dispose()
                return
            }
            banner.setAdSize(configured)
            banner.setBannerAdEventListener(BannerListener(this))
            overlay.addView(banner, FrameLayout.LayoutParams(-2, -2))
            apply()
            if (ads.current(this)) banner.loadAd(AdRequestMapper.build(request))
        } catch (error: Exception) {
            fail(error.toString(), FAILED)
        }
    }

    fun loaded() {
        if (!ads.current(this)) return
        val initial = !loaded
        loaded = true
        apply()
        if (initial) ads.event(this, "loaded")
    }

    fun failed(error: AdRequestError) {
        if (!ads.current(this) || loaded) return
        ads.event(this, "failed", Dictionary().apply {
            put("native_code", error.code.toString())
            put("description", error.description)
        }, terminal = true)
    }

    fun clicked() {
        if (loaded) ads.event(this, "clicked")
    }

    fun impression(data: ImpressionData?) {
        if (loaded) ads.event(this, "impression", Dictionary().apply { put("raw_data", data?.rawData) })
    }

    fun apply() {
        if (!ads.current(this)) return
        val banner = view ?: return
        val activity = ads.activity
        val overlay = ads.layout
        if (activity == null || activity.isFinishing || activity.isDestroyed ||
            overlay == null || banner.parent !== overlay
        ) {
            fail("Host Activity is unavailable")
            return
        }
        val size = banner.adSize ?: return
        val width = size.getWidthInPixels(activity)
        val height = size.getHeightInPixels(activity)
        val safe = overlay.safeRect()
        val gravity = Gravity.CENTER_HORIZONTAL or if (position == 0) Gravity.TOP else Gravity.BOTTOM
        if (overlay.paddingLeft != safe.left || overlay.paddingRight != overlay.width - safe.right ||
            overlay.paddingTop != safe.top || overlay.paddingBottom != overlay.height - safe.bottom
        ) {
            overlay.setPadding(safe.left, safe.top, overlay.width - safe.right, overlay.height - safe.bottom)
        }
        val old = banner.layoutParams as FrameLayout.LayoutParams
        if (old.width != width || old.height != height || old.gravity != gravity) {
            banner.layoutParams = FrameLayout.LayoutParams(width, height, gravity)
        }
        banner.visibility = if (loaded && visible && overlay.isAttachedToWindow &&
            width > 0 && height > 0 && width <= safe.width() && height <= safe.height()
        ) View.VISIBLE else View.GONE
        val density = activity.resources.displayMetrics.density.toDouble()
        val actual = Pair(width / density, height / density)
        if (loaded && lastSize != actual) {
            lastSize = actual
            ads.event(this, "size_changed", Dictionary().apply {
                put("width", actual.first)
                put("height", actual.second)
            })
        }
    }

    fun fail(description: String, code: Int = ERR_UNAVAILABLE) {
        ads.event(this, "plugin_failed", Dictionary().apply {
            put("plugin_code", code)
            put("description", description)
        }, terminal = true)
    }

    fun dispose() {
        val banner = view ?: return
        view = null
        banner.visibility = View.GONE
        banner.setBannerAdEventListener(null)
        (banner.parent as? ViewGroup)?.removeView(banner)
        banner.destroy()
    }
}
