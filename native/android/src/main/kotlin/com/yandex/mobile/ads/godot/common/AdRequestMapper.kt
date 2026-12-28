package com.yandex.mobile.ads.godot.common

import android.location.Location
import com.yandex.mobile.ads.common.AdRequest
import com.yandex.mobile.ads.common.AdTargeting
import com.yandex.mobile.ads.common.AdTheme
import org.godotengine.godot.Dictionary

internal object AdRequestMapper {

    fun build(data: Dictionary): AdRequest {
        val request = AdRequest.Builder(data["ad_unit_id"] as String)

        @Suppress("UNCHECKED_CAST")
        val parameters = data["parameters"] as Map<String, String>
        request.setParameters(parameters)

        val theme = (data["preferred_theme"] as Number).toInt()
        if (theme == 1) request.setPreferredTheme(AdTheme.LIGHT)
        if (theme == 2) request.setPreferredTheme(AdTheme.DARK)

        val targetingData = data["targeting"] as? Dictionary
        if (targetingData != null) {
            val targeting = AdTargeting.Builder()
            (targetingData["age"] as? String)?.let(targeting::setAge)
            (targetingData["gender"] as? String)?.let(targeting::setGender)
            (targetingData["context_query"] as? String)?.let(targeting::setContextQuery)
            (targetingData["context_tags"] as? Array<*>)
                ?.map { it as String }
                ?.let(targeting::setContextTags)
            (targetingData["location"] as? Dictionary)?.let {
                val location = Location("YandexMobileAds")
                location.latitude = (it["latitude"] as Number).toDouble()
                location.longitude = (it["longitude"] as Number).toDouble()
                location.accuracy = (it["accuracy"] as Number).toFloat()
                targeting.setLocation(location)
            }
            request.setTargeting(targeting.build())
        }

        return request.build()
    }
}
