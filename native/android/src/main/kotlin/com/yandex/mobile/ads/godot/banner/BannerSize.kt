package com.yandex.mobile.ads.godot.banner

import android.content.Context
import com.yandex.mobile.ads.banner.BannerAdSize
import kotlin.math.floor

internal object BannerSize {

    fun create(context: Context, mode: String, width: Double, maxHeight: Double): BannerAdSize {
        require(mode == "sticky" || mode == "inline")
        require(width.isFinite() && width >= 1 && width <= Int.MAX_VALUE)
        if (mode == "sticky") return BannerAdSize.sticky(context, floor(width).toInt())
        require(maxHeight.isFinite() && maxHeight >= 1 && maxHeight <= Int.MAX_VALUE)
        return BannerAdSize.inline(context, floor(width).toInt(), floor(maxHeight).toInt())
    }
}
