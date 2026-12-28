package com.yandex.mobile.ads.godot.banner

import org.godotengine.godot.Dictionary

internal data class BannerEvent(
    val id: String,
    val generation: Long,
    val type: String,
    val data: Dictionary
)
